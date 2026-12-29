#define _GNU_SOURCE

#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "libarchive/archive.h"
#include "libarchive/archive_entry.h"
#include "lzma/7z.h"
#include "lzma/7zAlloc.h"
#include "lzma/7zBuf.h"
#include "lzma/7zCrc.h"
#include "lzma/7zFile.h"

#if defined(_WIN32)
#include <windows.h>
#define EXPORT __declspec(dllexport)
#else
#include <sys/statvfs.h>
#define EXPORT __attribute__((visibility("default")))
#endif

// bzip2 asks for this when it is built without printing.
void bz_internal_error(int code) {
  (void)code;
  abort();
}

enum { A4_OK = 0, A4_DAMAGED = 1, A4_LOCKED = 2, A4_IO = 3, A4_CANCELLED = 4 };

typedef struct {
  const char *dir;
  const char *ends;
  FILE *names;
  int32_t count;
  int64_t size;
  volatile int32_t *state;
} Out;

static void at(Out *out, int64_t done, int64_t all) {
  if (all > 0) out->state[2] = (int32_t)(done >= all ? 1000 : done * 1000 / all);
}

/* A full disk may only show when the last bytes are written. */
static int shut(Out *out, FILE *f, int ok) {
  if (!ok) out->state[3] = errno;
  if (fclose(f) && ok) {
    out->state[3] = errno;
    ok = 0;
  }
  return ok;
}

static FILE *open_utf8(const char *path, const char *mode) {
#if defined(_WIN32)
  wchar_t wide[4096], m[8];
  if (!MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, 4096)) return NULL;
  MultiByteToWideChar(CP_UTF8, 0, mode, -1, m, 8);
  return _wfopen(wide, m);
#else
  return fopen(path, mode);
#endif
}

/* ends is a list such as ".jpg|.png|comicinfo.xml", in lower case. Empty takes everything. */
static int wanted(const Out *out, const char *name) {
  size_t n = strlen(name);
  if (strstr(name, "__MACOSX")) return 0;
  if (!*out->ends) return 1;
  for (const char *e = out->ends; *e;) {
    size_t m = strcspn(e, "|"), k = 0;
    while (n >= m && k < m) {
      char c = name[n - m + k];
      if (c >= 'A' && c <= 'Z') c = (char)(c + 32);
      if (c != e[k]) break;
      k++;
    }
    if (m && k == m) return 1;
    e += m + (e[m] == '|');
  }
  return 0;
}

static FILE *next_file(Out *out, const char *name) {
  char path[4096];
  snprintf(path, sizeof(path), "%s/%d", out->dir, out->count);
  FILE *f = open_utf8(path, "wb");
  if (!f) {
    out->state[3] = errno;
    return NULL;
  }
  fprintf(out->names, "%s\n", name);
  out->count++;
  out->state[1] = out->count;
  return f;
}

static int unpack_archive(const char *path, Out *out) {
  struct archive *a = archive_read_new();
  int result = A4_OK;
  archive_read_support_filter_bzip2(a);
  archive_read_support_format_rar(a);
  archive_read_support_format_rar5(a);
  archive_read_support_format_tar(a);
#if defined(_WIN32)
  wchar_t wide[4096];
  MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, 4096);
  int r = archive_read_open_filename_w(a, wide, 1 << 18);
#else
  int r = archive_read_open_filename(a, path, 1 << 18);
#endif
  if (r != ARCHIVE_OK) {
    archive_read_free(a);
    return A4_DAMAGED;
  }
  struct archive_entry *e;
  while ((r = archive_read_next_header(a, &e)) != ARCHIVE_EOF) {
    if (out->state[0]) { result = A4_CANCELLED; break; }
    if (r < ARCHIVE_WARN) { result = A4_DAMAGED; break; }
    if (archive_entry_is_encrypted(e) > 0) { result = A4_LOCKED; break; }
    const char *name = archive_entry_pathname_utf8(e);
    if (!name) name = archive_entry_pathname(e);
    const void *data;
    size_t size;
    la_int64_t from, end = 0;
    if (!name || archive_entry_filetype(e) != AE_IFREG || !wanted(out, name)) {
      // bzip2 can't jump over a file, so this only keeps the progress moving.
      if (archive_filter_code(a, 0) != ARCHIVE_FILTER_BZIP2) continue;
      while (!out->state[0] && archive_read_data_block(a, &data, &size, &from) == ARCHIVE_OK) at(out, archive_filter_bytes(a, -1), out->size);
      continue;
    }
    FILE *f = next_file(out, name);
    if (!f) { result = A4_IO; break; }
    while ((r = archive_read_data_block(a, &data, &size, &from)) == ARCHIVE_OK) {
      if (out->state[0]) { result = A4_CANCELLED; break; }
      at(out, archive_filter_bytes(a, -1), out->size);
      static const char zero[4096] = {0};
      while (end < from) {
        size_t gap = (size_t)(from - end < 4096 ? from - end : 4096);
        fwrite(zero, 1, gap, f);
        end += gap;
      }
      if (fwrite(data, 1, size, f) != size) { result = A4_IO; break; }
      end = from + (la_int64_t)size;
    }
    if (!shut(out, f, result != A4_IO)) result = A4_IO;
    if (result != A4_OK) break;
    if (r < ARCHIVE_WARN) { result = A4_DAMAGED; break; }
  }
  archive_read_free(a);
  return result;
}

static int unpack_7z(const char *path, Out *out) {
  static const ISzAlloc alloc = {SzAlloc, SzFree};
  static const ISzAlloc temp = {SzAllocTemp, SzFreeTemp};
  CFileInStream in;
  CLookToRead2 look;
  CSzArEx db;
  int result = A4_OK;
#if defined(_WIN32)
  wchar_t wide[4096];
  MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, 4096);
  if (InFile_OpenW(&in.file, wide)) return A4_IO;
#else
  if (InFile_Open(&in.file, path)) return A4_IO;
#endif
  FileInStream_CreateVTable(&in);
  in.wres = 0;
  LookToRead2_CreateVTable(&look, False);
  look.bufSize = 1 << 18;
  look.buf = (Byte *)ISzAlloc_Alloc(&alloc, look.bufSize);
  look.realStream = &in.vt;
  LookToRead2_INIT(&look)
  CrcGenerateTable();
  SzArEx_Init(&db);
  SRes res = SzArEx_Open(&db, &look.vt, &alloc, &temp);
  UInt32 block = 0xFFFFFFFF;
  Byte *buffer = NULL;
  size_t buffer_size = 0;
  for (UInt32 i = 0; res == SZ_OK && i < db.NumFiles; i++) {
    if (out->state[0]) { result = A4_CANCELLED; break; }
    at(out, i, db.NumFiles);
    if (SzArEx_IsDir(&db, i)) continue;
    size_t len = SzArEx_GetFileNameUtf16(&db, i, NULL);
    UInt16 *raw = (UInt16 *)malloc(len * 2);
    char *name = (char *)malloc(len * 3 + 1);
    SzArEx_GetFileNameUtf16(&db, i, raw);
    size_t n = 0;
    for (size_t k = 0; k + 1 < len; k++) {
      uint32_t c = raw[k];
      if (c < 0x80) name[n++] = (char)c;
      else if (c < 0x800) { name[n++] = (char)(0xC0 | c >> 6); name[n++] = (char)(0x80 | (c & 63)); }
      else { name[n++] = (char)(0xE0 | c >> 12); name[n++] = (char)(0x80 | ((c >> 6) & 63)); name[n++] = (char)(0x80 | (c & 63)); }
    }
    name[n] = 0;
    if (wanted(out, name)) {
      size_t offset = 0, size = 0;
      res = SzArEx_Extract(&db, &look.vt, i, &block, &buffer, &buffer_size, &offset, &size, &alloc, &temp);
      if (res == SZ_OK) {
        FILE *f = next_file(out, name);
        if (!f || !shut(out, f, fwrite(buffer + offset, 1, size, f) == size)) result = A4_IO;
      }
    }
    free(raw);
    free(name);
    if (result != A4_OK) break;
  }
  if (res == SZ_ERROR_UNSUPPORTED) result = A4_LOCKED;
  else if (res != SZ_OK) result = A4_DAMAGED;
  ISzAlloc_Free(&alloc, buffer);
  SzArEx_Free(&db, &alloc);
  ISzAlloc_Free(&alloc, look.buf);
  File_Close(&in.file);
  return result;
}

/* Writes the wanted files of an archive to dir as 0, 1, 2 and lists their names in
   dir/names. state[0] is set by the caller to cancel, state[1] counts files, state[2]
   goes from 0 to 1000 and state[3] says why a file couldn't be written. */
EXPORT int32_t a4_unpack(const char *path, const char *dir, const char *ends, int32_t *state) {
  unsigned char head[8] = {0};
  char list[4096];
  Out out = {dir, ends, NULL, 0, 0, state};
  FILE *f = open_utf8(path, "rb");
  if (!f) return A4_IO;
  size_t got = fread(head, 1, 8, f);
#if defined(_WIN32)
  if (!_fseeki64(f, 0, SEEK_END)) out.size = _ftelli64(f);
#else
  if (!fseeko(f, 0, SEEK_END)) out.size = ftello(f);
#endif
  fclose(f);
  if (got < 8) return A4_DAMAGED;
  snprintf(list, sizeof(list), "%s/names", dir);
  out.names = open_utf8(list, "wb");
  if (!out.names) {
    state[3] = errno;
    return A4_IO;
  }
  int r = memcmp(head, "7z\xBC\xAF\x27\x1C", 6) == 0 ? unpack_7z(path, &out) : unpack_archive(path, &out);
  if (!shut(&out, out.names, 1) && r == A4_OK) r = A4_IO;
  return r;
}

/* Bytes that can still be written where path is, or -1. */
EXPORT int64_t a4_free_space(const char *path) {
#if defined(_WIN32)
  wchar_t wide[4096];
  ULARGE_INTEGER room;
  if (!MultiByteToWideChar(CP_UTF8, 0, path, -1, wide, 4096) || !GetDiskFreeSpaceExW(wide, &room, NULL, NULL)) return -1;
  return (int64_t)room.QuadPart;
#else
  struct statvfs s;
  if (statvfs(path, &s)) return -1;
  return (int64_t)s.f_bavail * (int64_t)s.f_frsize;
#endif
}
