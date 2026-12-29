import 'dart:async';

import '../audio/say_like.dart';
import '../audio/voices.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../ui/app.dart';
import '../ui/keys_card.dart';
import '../ui/listening_settings.dart';
import '../ui/marks_sheet.dart';
import '../ui/open.dart';
import '../ui/player_screen.dart';
import '../ui/reader_chrome.dart';
import '../ui/reader_look.dart';
import '../ui/say_sheet.dart';
import '../ui/shell.dart';
import '../ui/soon.dart';
import '../ui/voice_sheet.dart';
import '../theme/tokens.dart';
import '../ui/widgets.dart';

/// The moments of the readers and the player that a picture can't wait for.
Future<void> goRead(String name, List<String> rest, Item last, void Function(String id) show) async {
  final context = shellNav.currentContext!, book = app.lib['moby']!;
  switch (name) {
    // where: the newest book, left five days ago.
    case 'where':
      last
        ..movedAt = clock().subtract(const Duration(days: 5))
        ..place = {'s': int.tryParse(rest.elementAtOrNull(0) ?? '') ?? 1, 'o': 0, 'page': int.tryParse(rest.elementAtOrNull(0) ?? '') ?? 1};
      await openBook(context, last);
    // dusk:0.7 is how far the voice has faded, and 1 is asleep.
    case 'dusk':
      show('pride');
      final d = app.player.drowse..to(double.tryParse(rest.elementAtOrNull(0) ?? '') ?? .7);
      unawaited(openSound(context, app.player));
      if (d.depth == 1) d.sleep();
    case 'say':
      await sayLikeThis(context, 'Queequeg', book: book);
    case 'said':
      SayLike(app.settings)
        ..set('Queequeg', 'kwee kweg', book: book)
        ..set('Tashtego', 'tash tay go', book: book)
        ..set('Adaeze', 'ah dah ay zay');
      goTo(const ListeningSettings());
      await openSheet<void>(app.rootContext, (_) => const SaidWords(), tall: true);
    case 'speed' || 'sound':
      show('pride');
      await openSheet<void>(app.rootContext, (_) => const SoundSheet());
    case 'sleep':
      show('pride');
      await openSheet<void>(app.rootContext, (_) => SleepSheet(value: app.player.sleep, onPick: app.player.setSleep));
    case 'minutes':
      await askNumber(app.rootContext, title: t('sleep.own'), label: t('sleep.minutes'), yes: t('sleep.set'), now: 30, max: 240, listen: true);
    case 'page':
      await askPage(app.rootContext, now: 12, count: 240);
    case 'look':
      await openSheet<void>(app.rootContext, (_) => ListView(shrinkWrap: true, children: [SheetTitle(t('look.title')), const LookControls()]), tall: true);
    case 'note':
      await writeNote(app.rootContext, quote: t('look.sample'), color: 1);
    case 'keys':
      await openKeys(app.rootContext, [([t('keys.space')], t('reader.nextPage')), ([t('keys.shift'), t('keys.space')], t('reader.previousPage')), (['L'], t('reader.listen')), ([t('keys.ctrl'), 'F'], t('reader.findWords'))]);
    case 'first':
      await firstVoice(app.rootContext, Engine.quick);
    case 'soon':
      goTo(Builder(builder: (context) => ColoredBox(color: context.c.canvas, child: LinesSoon(ink: context.c.text, label: t('reader.opening')))));
  }
}
