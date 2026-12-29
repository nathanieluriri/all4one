import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../motion/data.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'language_page.dart' show tellUs;
import 'licences.dart';
import 'nook.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'welcome.dart';
import 'widgets.dart';

export 'licences.dart' show LicencesScreen;

const appVersion = '0.3.0';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage(
    t('about.title'),
    (context, _) => [
      const SizedBox(height: 20),
      const Center(child: Nook(scale: .55)),
      const SizedBox(height: 4),
      Text(
        t('about.version', {'version': appVersion}),
        textAlign: TextAlign.center,
        style: T.bodyS.copyWith(color: context.c.text2),
      ),
      const SizedBox(height: 28),
      A4Row(t('about.line'), icon: A4Icons.libraryBig, sub: t('about.lineSub')),
      A4Row(t('welcome.again'), icon: A4Icons.sparkles, onTap: () => app.navigator.currentState!.push(WelcomeRoute(again: true))),
      A4Row(t('about.help'), icon: A4Icons.circleHelp, chevron: true, onTap: () => goTo(const HelpScreen())),
      A4Row(t('about.licences'), icon: A4Icons.fileText, sub: t('about.licencesSub'), chevron: true, onTap: () => goTo(const LicencesScreen())),
    ],
  );
}

/// What a report of a problem needs. Nothing about the reader or the books.
String aboutDevice() => 'all4one $appVersion, ${Platform.operatingSystem} ${Platform.operatingSystemVersion}, ${Lang.code}';

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});
  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String? _open = 'add';
  void _flip(String id) => setState(() => _open = _open == id ? null : id);

  static const _keys = [
    ('next', 'nextDoes'), ('back', 'backDoes'), ('ends', 'endsDoes'), ('T', 'contentsDoes'), ('B', 'mark'), ('search', 'searchDoes'), ('size', 'sizeDoes'), ('F11', 'fullDoes'), //
    ('play', 'playDoes'), ('skip', 'skipDoes'), ('speed', 'speedDoes'), ('open', 'add'), ('pages', 'pagesDoes'), ('esc', 'escDoes'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.c, desk = isWide(context), way = desk ? 'wide' : 'phone';
    Widget part(String id, String title, Widget child, {String? sub}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
          child: FoldIt(title, sub: sub, open: _open == id, onTap: () => _flip(id), child: child),
        );
    Widget says(String text) => Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 16), child: Text(text, style: T.bodyM.copyWith(color: c.text2)));
    Widget key(String k, String does) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 170, child: Text(k == k.toUpperCase() ? k : t('about.keys.$k'), style: T.labelL.copyWith(color: c.text))),
            Expanded(child: Text(switch (does) { 'mark' => t('common.markPage'), 'add' => t('settings.library.addFiles'), 'escDoes' => t('common.back'), _ => t('about.keys.$does') }, style: T.bodyM.copyWith(color: c.text2))),
          ]),
        );
    return A4Page(
      bar: TopBar(t('about.help')),
      children: [
        for (final q in const ['add', 'locked', 'both', 'tabs', 'save', 'notes']) part(q, t('about.$q'), says(t(const {'add', 'tabs'}.contains(q) ? 'about.${q}Answer.$way' : 'about.${q}Answer'))),
        if (desk) part('keys', t('about.keysTitle'), Padding(padding: const EdgeInsets.only(bottom: 10), child: Column(children: [for (final (k, does) in _keys) key(k, does)]))),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 4),
          child: Text(t('about.stuck'), style: T.titleM.copyWith(color: c.text)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Text(t('about.stuckBody'), style: T.bodyM.copyWith(color: c.text2)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(spacing: 12, runSpacing: 12, children: [
            Placed(
              Place.copy,
              ButtonData(t('about.copy'), () => unawaited(Clipboard.setData(ClipboardData(text: aboutDevice()))), look: Look.tonal, done: t('about.copied')),
              plain: (context, d) => A4Button(d.label, () {
                d.onTap!();
                showNote(d.done!);
              }, look: d.look),
            ),
            A4Button(t('about.tell'), tellUs, look: Look.outline),
          ]),
        ),
      ],
    );
  }
}
