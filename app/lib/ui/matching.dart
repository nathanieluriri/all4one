import 'dart:async';

import '../audio/packs.dart';
import '../data/fmt.dart' show bytes;
import '../data/models.dart';
import 'app.dart';
import 'pack_sheet.dart';
import 'widgets.dart';

const _model = 'It uses a speech model that is downloaded once and then works offline. English only. Your audio never leaves this device.';

/// Times the words of the linked ebook by listening to the audiobook.
Future<void> startMatching(BuildContext context, Item audio) async {
  final p = app.player;
  if (app.matcher.failed(audio, p.chapterIndex)) {
    showNote('The words in this chapter don\'t match the ebook closely enough');
    return;
  }
  if (!await needPack(context, Pack.ears, title: 'Match the words to the voice', body: 'all4one listens to each chapter and finds when every word is said, so the highlight stays exact. $_model')) return;
  p.reloadPairing();
}

/// Writes down the words of an audiobook that has no ebook.
Future<bool> startTranscribing(BuildContext context, Item audio) async {
  if (!await needPack(context, Pack.ears, title: 'Transcribe the audio', body: 'all4one writes down what it hears, one chapter at a time, starting with the one you\'re on. Expect a few mistakes. $_model It also gets ${bytes(Pack.points.bytes)} more to add capital letters and full stops.') &&
      app.packs.progress(Pack.ears) == null) {
    return false;
  }
  unawaited(app.packs.download(Pack.points));
  audio.extra['hear'] = true;
  app.lib.store.putItem(audio);
  return true;
}
