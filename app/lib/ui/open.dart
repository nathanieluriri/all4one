import 'dart:async';

import '../audio/player.dart';
import '../audio/sound.dart';
import '../data/models.dart';
import 'app.dart';
import 'comic_reader.dart';
import 'ebook_reader.dart';
import 'flight.dart';
import 'party.dart';
import 'pdf_reader.dart';
import 'player_screen.dart';
import 'sync_screen.dart';
import 'widgets.dart';

/// Opens any item where it was left, or at [place].
Future<void> openBook(BuildContext context, Item item, {Map<String, dynamic>? place, bool narrate = false}) async {
  if (place == null && app.sync.ahead.isNotEmpty) await askSync(context, only: item);
  if (!context.mounted) return;
  item
    ..openedAt = app.settings.incognito ? item.openedAt : clock()
    ..startedAt ??= clock();
  app.lib.save(item);
  if (item.isAudio) return openPlayer(context, item, at: place?['ms'] as int?);
  await Navigator.of(context, rootNavigator: true).push(
    bookRoute<void>(
      context,
      app.lib.titleOf(item),
      (_) => switch (item.kind) {
        Kind.comic => ComicReader(item: item, page: place?['page'] as int?),
        Kind.pdf => PdfReader(item: item, place: place, narrate: narrate),
        _ => EbookReader(item: item, place: place, narrate: narrate),
      },
    ),
  );
  party();
}

Future<void> openPlayer(BuildContext context, Item item, {int? at, bool play = true}) async {
  app.use(app.player);
  unawaited(app.player.open(item, at: at, play: play));
  await _slideUp(context, const PlayerScreen());
  party();
}

Future<void> _slideUp(BuildContext context, Widget page) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    pageBuilder: (_, _, _) => page,
    transitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (_, a, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ),
);

Future<void> openSound(BuildContext context, Sound sound, {bool along = false}) async {
  if (sound is Player) {
    await _slideUp(context, PlayerScreen(along: along));
    return party();
  }
  if (sound.item case final i?) await openBook(context, i, place: const {'here': true});
}
