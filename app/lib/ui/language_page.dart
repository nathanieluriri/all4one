import 'dart:async';

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/lang.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'settings_screen.dart';
import 'widgets.dart';

/// Where a reader can tell that a word is wrong.
const _page = 'https://github.com/nathanieluriri/all4one/issues';

/// Opens that page in the browser. Where there is none, the address is copied, so nobody stands before a dead button.
Future<void> tellUs() async {
  if (await launchUrl(Uri.parse(_page), mode: LaunchMode.externalApplication).catchError((Object _) => false)) return;
  showNote(t('about.noBrowser'), action: t('about.copyAddress'), onAction: () => unawaited(Clipboard.setData(const ClipboardData(text: _page))));
}

/// The language of the app and that of its sound words. Both change at once.
class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key});

  @override
  Widget build(BuildContext context) => SettingsPage(t('language.title'), (context, s) {
        final codes = Lang.names.keys.toList();
        return [
          Placed(
            Place.pick,
            ChoiceData([for (final n in Lang.names.values) Option(n)], codes.indexOf(s.lang), (i) => s.set('lang', codes[i])),
            plain: (context, _) => Column(children: [
              for (final MapEntry(key: code, value: name) in Lang.names.entries)
                Semantics(
                  selected: code == s.lang,
                  child: A4Row(name, onTap: () => s.set('lang', code), trailing: code == s.lang ? A4Icon2(A4Icons.check, context.c.accent) : null),
                ),
            ]),
          ),
          foot(context, t('language.books')),
          Heading(t('language.wordsTitle')),
          A4Row(t('language.words'), icon: A4Icons.type, sub: t('language.wordsSub'), value: soundWordsNow(), onTap: () => pickSoundWords(context)),
          foot(context, t('language.new')),
          A4Row(t('language.tell'), icon: A4Icons.circleHelp, sub: t('language.tellSub'), onTap: tellUs),
        ];
      });
}

String soundWordsNow() => Lang.names[app.settings.soundWords] ?? t('language.same');

Future<void> pickSoundWords(BuildContext context) async {
  final v = await pickOne(context, t('language.words'), {'': t('language.same'), ...Lang.names}, app.settings.soundWords ?? '', sub: t('language.wordsSub'));
  if (v != null) app.settings.set('soundWords', v.isEmpty ? null : v);
}
