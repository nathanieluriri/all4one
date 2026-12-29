import 'dart:async';

import '../audio/packs.dart';
import '../data/lang.dart';
import '../data/models.dart';
import 'app.dart';
import 'pack_sheet.dart';
import 'widgets.dart';

/// Times the words of the linked ebook by listening to the audiobook.
Future<void> startMatching(BuildContext context, Item audio) async {
  final p = app.player;
  if (app.matcher.failed(audio, p.chapterIndex)) {
    showNote(t('match.failed'));
    return;
  }
  final n = p.chapterIndex;
  if (!await needPack(context, Pack.ears, title: t('match.askTitle'), body: t('match.askBody')) && app.packs.progress(Pack.ears) == null) return;
  app.matcher.wish(audio, n);
  p.reloadPairing();
}

/// Writes down the words of an audiobook that has no ebook.
Future<bool> startTranscribing(BuildContext context, Item audio) async {
  final n = app.player.item?.id == audio.id ? app.player.chapterIndex : 0;
  if (!await needPack(context, Pack.ears, also: [Pack.points], title: t('match.writeTitle'), body: t('match.writeBody')) && app.packs.progress(Pack.ears) == null) return false;
  unawaited(getPack(Pack.points));
  audio.extra['hear'] = true;
  app.lib.store.putItem(audio);
  app.matcher.wish(audio, n);
  return true;
}
