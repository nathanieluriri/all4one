import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart';

import '../formats/audio_meta.dart';
import '../formats/book.dart';
import '../formats/comic.dart';
import '../formats/open_book.dart';
import '../formats/unpack.dart';
import '../formats/zip.dart' show naturalCompare;
import '../platform/work.dart';
import 'library.dart';
import 'models.dart';

class ImportReport {
  final added = <Item>[];
  final already = <Item>[];
  final paired = <Item>[];

  /// File name and what went wrong, in words the reader can act on.
  final failed = <(String, String)>[];

  /// How many books a Stop left out.
  int left = 0;
}

/// What is happening right now, for the progress strip in the library.
class ImportState {
  const ImportState(this.done, this.total, this.name);
  final int done, total;
  final String name;
}

class _Job {
  _Job(this.files, this.name, {this.folder = false});
  final List<String> files;
  final String name;
  final bool folder;
}

class Importer {
  Importer(this.lib);
  final Library lib;
  final state = ValueNotifier<ImportState?>(null);
  Future<void> _queue = Future.value();
  bool _halt = false;

  /// Leaves out the books that are not in yet.
  void stop() => _halt = true;

  /// Files that are already copies, such as ones Android handed over, can be
  /// moved into the library instead of copied again.
  Future<ImportReport> add(List<String> paths, {bool move = false}) {
    final done = Completer<ImportReport>();
    _queue = _queue.then((_) async {
      final report = ImportReport();
      _halt = false;
      try {
        final jobs = await _plan(paths);
        Future<void> all([Progress? progress]) async {
          for (final (i, j) in jobs.indexed) {
            if (_halt) {
              report.left = jobs.length - i;
              return;
            }
            state.value = ImportState(i, jobs.length, j.name);
            progress?.call(i / jobs.length, 'Book ${i + 1} of ${jobs.length}');
            await _one(j, move, report);
          }
        }

        await (_big(jobs) ? Work.run('Adding books', all, about: this, onStop: (_) => stop()) : all());
      } finally {
        state.value = null;
        done.complete(report);
      }
    });
    return done.future;
  }

  /// Whether the reader may well leave the app before these are in.
  static bool _big(List<_Job> jobs) {
    if (jobs.length >= 10) return true;
    var size = 0;
    for (final f in jobs.expand((j) => j.files)) {
      final s = FileStat.statSync(f);
      if (s.type == FileSystemEntityType.file && (size += s.size) > 50 << 20) return true;
    }
    return false;
  }

  static String extOf(String path) => p.extension(path).replaceFirst('.', '').toLowerCase();
  static bool supported(String path) => fileKinds.containsKey(extOf(path));

  Future<List<_Job>> _plan(List<String> paths) async {
    final jobs = <_Job>[];
    final loose = <String>[];
    for (final path in paths) {
      if (await FileSystemEntity.isDirectory(path)) {
        await _folder(Directory(path), jobs);
      } else {
        loose.add(path);
      }
    }
    final audio = <String, List<String>>{};
    for (final f in loose) {
      final kind = fileKinds[extOf(f)];
      if (kind == Kind.audio && extOf(f) != 'm4b') {
        (audio[p.dirname(f)] ??= []).add(f);
      } else {
        jobs.add(_Job([f], p.basename(f)));
      }
    }
    for (final list in audio.values) {
      jobs.addAll(await _audioGroups(list));
    }
    return jobs;
  }

  Future<void> _folder(Directory dir, List<_Job> jobs) async {
    final files = <String>[], dirs = <Directory>[];
    try {
      await for (final e in dir.list(followLinks: false)) {
        if (p.basename(e.path).startsWith('.')) continue;
        if (e is Directory) dirs.add(e);
        if (e is File) files.add(e.path);
      }
    } on FileSystemException {
      return;
    }
    files.sort(naturalCompare);
    final audio = files.where((f) => fileKinds[extOf(f)] == Kind.audio && extOf(f) != 'm4b').toList();
    final pictures = files.where(isPicture).toList();
    final others = files.where((f) => supported(f) && !audio.contains(f)).toList();
    jobs.addAll([
      for (final f in others) _Job([f], p.basename(f)),
    ]);
    if (audio.isNotEmpty) jobs.addAll(await _audioGroups(audio));
    if (audio.isEmpty && others.isEmpty && pictures.length >= 3) {
      jobs.add(_Job(pictures, p.basename(dir.path), folder: true));
    }
    for (final d in dirs..sort((a, b) => naturalCompare(a.path, b.path))) {
      await _folder(d, jobs);
    }
  }

  /// Files next to each other that share an album are one audiobook.
  Future<List<_Job>> _audioGroups(List<String> files) async {
    if (files.length == 1) return [_Job(files, p.basename(files.first))];
    final by = <String, List<String>>{};
    for (final f in files) {
      String? album;
      try {
        album = (await readAudio(f)).album;
      } on Object {
        album = null;
      }
      (by[album ?? ''] ??= []).add(f);
    }
    return [
      for (final e in by.entries)
        if (e.key.isEmpty && e.value.length < 3)
          for (final f in e.value) _Job([f], p.basename(f))
        else
          _Job(e.value..sort(naturalCompare), e.key.isEmpty ? p.basename(p.dirname(e.value.first)) : e.key),
    ];
  }

  static Future<String> fingerprint(String path) async {
    final f = await File(path).open();
    try {
      final size = await f.length();
      const part = 1 << 18;
      final out = BytesBuilder()..add('$size'.codeUnits);
      for (final at in {0, size ~/ 2, size - part}) {
        await f.setPosition(at.clamp(0, size));
        out.add(await f.read(part));
      }
      return sha256.convert(out.takeBytes()).toString();
    } finally {
      await f.close();
    }
  }

  Future<void> _one(_Job job, bool move, ImportReport report) async {
    final source = job.files.first;
    var fmt = job.folder ? 'cbz' : extOf(source);
    final id = newId();
    final dir = Directory(p.join(lib.root, id));
    try {
      if (!job.folder && !fileKinds.containsKey(fmt)) {
        final real = switch (await sniff(source)) {
          'pdf' => 'pdf',
          'mobi' => 'mobi',
          _ => null,
        };
        if (real == null) throw FormatException(_unsupported(fmt));
        fmt = real;
      }
      if (await File(source).length() == 0) throw const FormatException('This file is empty');
      final hash = await fingerprint(source) + (job.files.length > 1 ? ':${job.files.length}' : '');
      final same = lib.everything.where((i) => i.hash == hash).firstOrNull;
      if (same != null) {
        report.already.add(same);
        return;
      }
      await dir.create(recursive: true);
      final kind = fileKinds[fmt]!;
      final item = Item(id: id, kind: kind, fmt: fmt, title: p.basenameWithoutExtension(job.name), addedAt: clock())..hash = hash;
      final chapters = <Chapter>[], tracks = <Track>[];
      switch (kind) {
        case Kind.ebook:
          await _take(source, p.join(dir.path, item.file = 'book.$fmt'), move);
          chapters.addAll(await _ebook(item, dir.path));
        case Kind.pdf:
          await _take(source, p.join(dir.path, item.file = 'book.pdf'), move);
          chapters.addAll(await _pdf(item, dir.path));
        case Kind.comic:
          item.file = 'book.cbz';
          chapters.addAll(await _comic(item, job, dir.path, move));
        case Kind.audio:
          await _audio(item, job, dir.path, move, chapters, tracks);
      }
      item.size = await _sizeOf(dir);
      lib.add(item, chapters: chapters, tracks: tracks);
      report.added.add(item);
      _pair(item, report);
    } on LockedFile catch (e) {
      report.failed.add((job.name, '$e'));
    } on FormatException catch (e) {
      report.failed.add((job.name, e.message));
    } on FileSystemException catch (e) {
      final full = const {28, 112, 122}.contains(e.osError?.errorCode);
      report.failed.add((job.name, full ? 'There is not enough space on this device' : 'This file couldn\'t be read'));
    } on Object catch (e) {
      debugPrint('import ${job.name}: $e');
      report.failed.add((job.name, 'This file is damaged or not what its name says'));
    } finally {
      if (lib[id] == null && dir.existsSync()) await dir.delete(recursive: true);
    }
  }

  static String _unsupported(String fmt) => switch (fmt) {
    'acsm' => 'This is an Adobe download ticket, not a book. Locked store files can\'t be opened here',
    'kfx' || 'azw4' || 'aax' || 'aa' => 'This file is locked by its store, so it can\'t be opened here',
    'doc' => 'Old Word files aren\'t supported. Save it as DOCX first',
    '' => 'This kind of file isn\'t supported',
    _ => '${fmt.toUpperCase()} files aren\'t supported',
  };

  static Future<void> _take(String from, String to, bool move) async {
    if (move) {
      try {
        await File(from).rename(to);
        return;
      } on FileSystemException {
        // A move across drives isn't possible, so it is copied below.
      }
    }
    await File(from).copy(to);
    if (move) await File(from).delete();
  }

  static Future<int> _sizeOf(Directory d) async {
    var n = 0;
    await for (final f in d.list()) {
      if (f is File) n += await f.length();
    }
    return n;
  }

  Future<List<Chapter>> _ebook(Item item, String dir) async {
    final book = await openBook(p.join(dir, item.file), item.fmt);
    try {
      _details(item, book.meta);
      final lens = <int>[];
      final anchors = <(int, String), int>{};
      final wanted = {
        for (final t in book.toc)
          if (t.anchor != null) (t.section, t.anchor!),
      };
      final heads = <(int, String?)>[];
      for (var i = 0; i < book.sections.length; i++) {
        final doc = await loadSection(book, i);
        lens.add(doc.length);
        for (final w in wanted.where((w) => w.$1 == i)) {
          anchors[w] = doc.anchor(w.$2) ?? 0;
        }
        heads.add((i, book.sections[i].title ?? doc.blocks.where((b) => b.kind == BlockKind.heading).firstOrNull?.text));
        if (i % 4 == 3) await Future<void>.delayed(Duration.zero);
      }
      if (lens.fold(0, (a, b) => a + b) < 2) throw const FormatException('There is no text in this book');
      item.extra['lens'] = lens;
      final toc = book.toc.where((t) => t.section < lens.length).toList();
      final list = <Chapter>[];
      for (final (i, t) in toc.indexed) {
        final leaf = i + 1 >= toc.length || toc[i + 1].depth <= t.depth;
        list.add(Chapter(t.title, t.section, t.anchor == null ? 0 : anchors[(t.section, t.anchor!)]!, depth: leaf ? t.depth : -1 - t.depth));
      }
      if (list.where((c) => c.depth >= 0).length < 2) {
        list
          ..clear()
          ..addAll([
            for (final (i, h) in heads)
              if (lens[i] > 60) Chapter(h ?? 'Part ${i + 1}', i, 0),
          ]);
      }
      if (list.isEmpty) list.add(Chapter(item.title, 0, 0));
      item.units = list.where((c) => c.depth >= 0).length;
      await _cover(item, dir, await book.cover());
      return list;
    } finally {
      await book.close();
    }
  }

  Future<List<Chapter>> _pdf(Item item, String dir) async {
    await pdfrxFlutterInitialize();
    final PdfDocument doc;
    try {
      doc = await PdfDocument.openFile(p.join(dir, item.file));
    } on PdfPasswordException {
      throw const FormatException('This PDF has a password. Save a copy without it first');
    } on PdfException {
      throw const FormatException('This PDF is damaged');
    }
    try {
      item.units = doc.pages.length;
      if (item.units == 0) throw const FormatException('There are no pages in this PDF');
      final page = await doc.pages.first.ensureLoaded();
      final h = (480 * page.height / page.width).round();
      final img = await page.render(fullWidth: 480, fullHeight: h.toDouble(), width: 480, height: h, backgroundColor: 0xffffffff);
      if (img != null) {
        final done = Completer<ui.Image>();
        ui.decodeImageFromPixels(img.pixels, img.width, img.height, ui.PixelFormat.bgra8888, done.complete);
        final png = await (await done.future).toByteData(format: ui.ImageByteFormat.png);
        img.dispose();
        await File(p.join(dir, item.cover = 'cover.png')).writeAsBytes(png!.buffer.asUint8List());
      }
      final out = <Chapter>[];
      void walk(List<PdfOutlineNode> nodes, int depth) {
        for (final n in nodes) {
          if (n.dest != null && n.title.trim().isNotEmpty) out.add(Chapter(n.title.trim(), n.dest!.pageNumber - 1, 0, depth: depth));
          walk(n.children, depth + 1);
        }
      }

      walk(await doc.loadOutline(), 0);
      return out;
    } finally {
      await doc.dispose();
    }
  }

  Future<List<Chapter>> _comic(Item item, _Job job, String dir, bool move) async {
    final out = p.join(dir, item.file);
    if (job.folder) {
      await packFolder(job.files, out);
    } else if (await sniff(job.files.first) == 'zip') {
      await _take(job.files.first, out, move);
    } else {
      await repackComic(job.files.first, out);
      if (move) await File(job.files.first).delete();
    }
    final comic = await ComicBook.open(out);
    try {
      _details(item, comic.meta);
      item.units = comic.pages.length;
      if (comic.rightToLeft) item.extra['mode'] = 'rtl';
      await _cover(item, dir, await comic.page(0));
      final issues = <Chapter>[];
      String? last;
      for (final (n, page) in comic.pages.indexed) {
        final folder = p.posix.dirname(page);
        if (folder != last) issues.add(Chapter(p.posix.basename(folder), n, 0));
        last = folder;
      }
      if (issues.length < 2) return const [];
      item.extra['issues'] = issues.length;
      return issues;
    } finally {
      await comic.close();
    }
  }

  Future<void> _audio(Item item, _Job job, String dir, bool move, List<Chapter> chapters, List<Track> tracks) async {
    final read = <(String, AudioInfo)>[];
    for (final f in job.files) {
      read.add((f, await readAudio(f)));
    }
    if (read.length > 1 && read.every((r) => r.$2.track != null) && {for (final r in read) r.$2.track}.length == read.length) {
      read.sort((a, b) => a.$2.track!.compareTo(b.$2.track!));
    }
    var at = 0;
    Uint8List? cover;
    for (final (i, (path, info)) in read.indexed) {
      if (info.durationMs <= 0) info.durationMs = await measure?.call(path) ?? 0;
      if (info.durationMs <= 0) throw const FormatException('The length of this audio couldn\'t be read');
      final name = read.length == 1 ? 'audio.${extOf(path)}' : '${'${i + 1}'.padLeft(4, '0')}.${extOf(path)}';
      if (i == 0) item.file = name;
      await _take(path, p.join(dir, name), move);
      tracks.add(Track(name, at, info.durationMs));
      if (info.chapters.isEmpty) {
        final title = info.title ?? (read.length == 1 ? null : p.basenameWithoutExtension(path));
        chapters.add(Chapter(title ?? 'Chapter ${chapters.length + 1}', at, at + info.durationMs));
      } else {
        for (final (n, c) in info.chapters.indexed) {
          final end = n + 1 < info.chapters.length ? info.chapters[n + 1].startMs : info.durationMs;
          if (end > c.startMs) chapters.add(Chapter(c.title, at + c.startMs, at + end));
        }
      }
      at += info.durationMs;
      cover ??= info.cover;
    }
    final first = read.first.$2;
    item
      ..durationMs = at
      ..units = chapters.length
      ..title = first.album ?? (read.length == 1 ? first.title : null) ?? _title(job.name)
      ..author = first.artist ?? ''
      ..year = first.year
      ..description = first.comment;
    if (first.genre != null && first.genre!.toLowerCase() != 'audiobook') item.tags = [first.genre!];
    if (cover == null && read.length > 1) {
      final folder = Directory(p.dirname(job.files.first));
      final pictures = folder.listSync().map((e) => e.path).where(isPicture).toList()..sort();
      if (pictures.isNotEmpty) cover = await File(pictures.first).readAsBytes();
    }
    await _cover(item, dir, cover);
  }

  /// Asks the audio engine for a length the file headers don't give.
  static Future<int> Function(String path)? measure;

  static String _title(String name) {
    var t = name;
    if (supported(t)) t = p.basenameWithoutExtension(t);
    return t.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  void _details(Item item, BookMeta m) {
    var author = m.author ?? '', title = m.title ?? '';
    if (title.isEmpty) {
      title = _title(item.title);
      final cut = title.split(' - ');
      if (cut.length == 2 && author.isEmpty) {
        author = cut[0].trim();
        title = cut[1].trim();
      }
    }
    item
      ..title = title
      ..author = author
      ..series = m.series
      ..seriesNo = m.seriesNo
      ..year = m.year
      ..language = m.language
      ..description = m.description
      ..tags = m.subjects.take(6).toList();
  }

  /// Covers are kept at twice the size they are shown, so a long shelf scrolls
  /// smoothly on a slow phone.
  static Future<void> _cover(Item item, String dir, Uint8List? bytes) async {
    if (bytes == null || bytes.length < 100) return;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final about = await ui.ImageDescriptor.encoded(buffer);
      if (about.width < 40 || about.height < 40) return;
      final codec = await about.instantiateCodec(targetWidth: about.width > 480 ? 480 : null);
      final image = (await codec.getNextFrame()).image;
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      item.cover = 'cover.png';
      await File(p.join(dir, item.cover)).writeAsBytes(png!.buffer.asUint8List());
    } on Object {
      item.cover = null;
    }
  }

  static Future<void> setCover(Library lib, Item item, Uint8List bytes) async {
    final dir = p.join(lib.root, item.id);
    final old = item.cover;
    final next = Item(id: item.id, kind: item.kind, fmt: item.fmt, title: '', addedAt: item.addedAt);
    await _cover(next, dir, bytes);
    if (next.cover == null) return;
    final name = 'cover-${newId().substring(0, 4)}.png';
    await File(p.join(dir, 'cover.png')).rename(p.join(dir, name));
    if (old != null && old != 'cover.png') {
      final f = File(p.join(dir, old));
      if (f.existsSync()) await f.delete();
    }
    item.cover = name;
    lib.save(item);
  }

  static String _key(String s) {
    var t = s.toLowerCase().split(RegExp(r'[;:(\[]')).first;
    t = t.replaceAll(RegExp(r"['’]"), '').replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();
    return t.replaceFirst(RegExp(r'^(the|a|an) '), '').replaceFirst(RegExp(r' unabridged$'), '');
  }

  static bool sameWork(Item a, Item b) {
    if (_key(a.title).isEmpty || _key(a.title) != _key(b.title)) return false;
    final x = _key(a.author).split(' ').toSet(), y = _key(b.author).split(' ').toSet();
    return x.intersection(y).any((w) => w.length > 2);
  }

  void _pair(Item item, ImportReport report) {
    if (item.kind != Kind.ebook && !item.isAudio) return;
    final match = lib.everything
        .where((o) => o.id != item.id && o.pair == null && o.isAudio != item.isAudio && (o.isAudio || o.kind == Kind.ebook) && sameWork(o, item))
        .firstOrNull;
    if (match == null) return;
    item.isAudio ? lib.link(match, item) : lib.link(item, match);
    report.paired.add(lib.titleOf(item));
  }
}
