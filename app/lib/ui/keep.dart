import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../audio/join.dart';
import '../audio/tally.dart';
import '../audio/voices.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../platform/files.dart';
import '../platform/work.dart';
import 'app.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

Future<void> _keep(String from, String name, {required bool audio}) async {
  final folder = await Files.keep(from, name, audio: audio);
  if (folder != null) showNote(folder.isEmpty ? t('item.savedFile', {'name': name}) : t('folder.saved', {'folder': folder}));
}

/// Puts a copy of a book into the folder that other apps see.
Future<void> keepBook(Item i) async {
  final from = app.lib.path(i);
  try {
    await _keep(from, Files.nameOf(i.title, i.fmt == 'cbr' || i.fmt == 'cb7' || i.fmt == 'cbt' ? 'cbz' : i.fmt), audio: i.isAudio);
  } on Object catch (e) {
    debugPrint('keep: $e');
    showNote(t('folder.failed'));
  }
}

/// Makes one audiobook of everything a voice has said of [i], with its chapters, and puts it into that folder.
Future<void> keepSpoken(Item i, Count count) async {
  final work = Directory(p.join(app.dir, 'joining')), out = p.join(work.path, '${i.id}.flac');
  if (Work.jobs.any((j) => j.about == (i.id, 'join'))) return;
  final voice = voiceName(count.voice);
  var off = false;
  try {
    await Work.run(t('join.making', {'book': i.title}), (at) async {
      final v = madeVoices.where((v) => v.id == count.voice).firstOrNull ?? await app.narrator.choice.byId(count.voice), lines = v == null ? null : await app.tally.lines(i, v, count.lang);
      if (lines == null || !lines.count.whole) throw const FormatException('not all is there');
      final sounds = p.join(app.dir, 'speech', i.id), names = app.lib.store.chapters(i.id), chapters = <(int, String)>[];
      final files = <String>[];
      for (final (n, x) in lines.all.indexed) {
        final c = lines.chapterOf[n], flac = p.join(sounds, '${x.name}.flac');
        if (n == 0 || c != lines.chapterOf[n - 1]) chapters.add((n, names.elementAtOrNull(c)?.title ?? '${c + 1}'));
        files.add(File(flac).existsSync() ? flac : p.join(sounds, '${x.name}.wav'));
      }
      await work.create(recursive: true);
      // The phone copies it out of here, so for a moment there are two.
      final need = lines.count.bytes * 2 + (64 << 20), free = await app.packs.free(app.dir);
      if (free != null && free < need) throw FileSystemException('no room', out);
      await joinFlac((
        files: files,
        chapters: chapters,
        tags: {'TITLE': i.title, 'ALBUM': i.title, if (i.author.isNotEmpty) 'ARTIST': i.author, 'PERFORMER': voice, 'GENRE': 'Audiobook'},
        cover: app.lib.coverPath(i),
        out: out,
      ), onPart: (x) => at(x * .9), stopped: () => off);
      if (!off) await _keep(out, Files.nameOf('${i.title} ($voice)', 'flac'), audio: true);
    }, about: (i.id, 'join'), onStop: (_) => off = true);
  } on JoinStopped {
    return;
  } on Object catch (e) {
    debugPrint('join: $e');
    showNote(t('join.failed'));
  } finally {
    if (work.existsSync()) work.deleteSync(recursive: true);
  }
}
