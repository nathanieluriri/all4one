import 'dart:async';

import '../audio/packs.dart';
import '../data/models.dart';
import 'app.dart';
import 'pack_sheet.dart';
import 'widgets.dart';

const _once = 'What it needs is downloaded once and then works offline. English only. Your audio never leaves this device.';

/// Times the words of the linked ebook by listening to the audiobook.
Future<void> startMatching(BuildContext context, Item audio) async {
  final p = app.player;
  if (app.matcher.failed(audio, p.chapterIndex)) {
    showNote('The words in this chapter don\'t match the ebook closely enough');
    return;
  }
  final n = p.chapterIndex;
  if (!await needPack(context, Pack.ears, title: 'Match the words to the voice', body: 'all4one listens to each chapter and finds when every word is said, so the highlight stays exact. $_once') && app.packs.progress(Pack.ears) == null) return;
  app.matcher.wish(audio, n);
  p.reloadPairing();
}

/// Writes down the words of an audiobook that has no ebook.
Future<bool> startTranscribing(BuildContext context, Item audio) async {
  final n = app.player.item?.id == audio.id ? app.player.chapterIndex : 0;
  if (!await needPack(context, Pack.ears, also: [Pack.points], title: 'Transcribe the audio', body: 'all4one writes down what it hears, one chapter at a time, starting with the one you\'re on. Expect a few mistakes. $_once') && app.packs.progress(Pack.ears) == null) return false;
  unawaited(getPack(Pack.points));
  audio.extra['hear'] = true;
  app.lib.store.putItem(audio);
  app.matcher.wish(audio, n);
  return true;
}
