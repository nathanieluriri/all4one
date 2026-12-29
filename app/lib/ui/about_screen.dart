import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'nook.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'welcome.dart';
import 'widgets.dart';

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
      A4Row(t('about.licences'), icon: A4Icons.fileText, sub: t('about.licencesSub'), chevron: true, onTap: () => goTo(const LicencesScreen())),
    ],
  );
}

class LicencesScreen extends StatefulWidget {
  const LicencesScreen({super.key});
  @override
  State<LicencesScreen> createState() => _LicencesScreenState();
}

class _LicencesScreenState extends State<LicencesScreen> {
  late final _list = _read();

  Future<List<(String, String)>> _read() async {
    final by = <String, StringBuffer>{};
    await for (final e in LicenseRegistry.licenses) {
      final text = e.paragraphs.map((p) => p.text).join('\n\n');
      for (final n in e.packages) {
        (by[n] ??= StringBuffer()).write('$text\n\n');
      }
    }
    for (final (n, f) in const [('Reddit Sans', 'RedditSans'), ('Literata', 'literata'), ('Atkinson Hyperlegible', 'atkinsonhyperlegiblenext'), ('Noto Sans, a few letters of it', 'NotoLetters')]) {
      by['$n (font)'] = StringBuffer(await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
    }
    for (final (n, f, note) in const [
      ('libarchive', 'libarchive', ''),
      ('bzip2', 'bzip2', ''),
      ('LZMA SDK', '', 'Igor Pavlov placed the LZMA SDK in the public domain. https://7-zip.org/sdk.html'),
      ('Lucide (icons)', 'lucide', ''),
      ('Sakuga VFX, Rubber Hose UI, Pixel Worlds, Cockpit UI and Soap Film UI (animations)', 'motion', 'The five families of animations are drawn after these.'),
      ('Knewave (sound words)', 'knewave', ''),
      ('Reggae One (sound words)', 'reggaeone', ''),
      ('PDFium', 'pdfium', 'Draws PDF pages. https://pdfium.googlesource.com/pdfium'),
      ('mpv and FFmpeg', 'lgpl', 'Plays audiobooks. Both are used unchanged, as separate library files. Their code is at https://github.com/mpv-player/mpv and https://ffmpeg.org'),
      ('sherpa-onnx', 'apache', 'Makes and hears speech on this device. https://github.com/k2-fsa/sherpa-onnx'),
      ('Kitten TTS (the Quick voices)', 'apache', 'By KittenML. The weights are stored smaller; nothing else was changed. https://github.com/KittenML/KittenTTS'),
      ('Kokoro (the Natural voices)', 'apache', 'By hexgrad. On computers the weights are stored smaller; nothing else was changed. The English word list comes from Misaki, by the same author. https://huggingface.co/hexgrad/Kokoro-82M'),
      ('Supertonic 3 (the Worldwide voices)', '', 'By Supertone Inc., under the OpenRAIL-M licence, which has rules for its use. They are shown before the download, and the full text is at https://huggingface.co/Supertone/supertonic-3/blob/main/LICENSE'),
      ('ONNX Runtime', '', 'Copyright (c) Microsoft Corporation. MIT License. https://github.com/microsoft/onnxruntime'),
    ]) {
      by[n] = StringBuffer([if (note.isNotEmpty) note, if (f.isNotEmpty) await rootBundle.loadString('assets/licences/$f.txt')].join('\n\n'));
    }
    final names = by.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return [for (final n in names) (n, by[n].toString())];
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _list,
    builder: (context, f) => A4Page(
      bar: TopBar(t('about.licences')),
      children: [
        for (final (name, text) in f.data ?? const <(String, String)>[])
          A4Row(
            name,
            onTap: () => openSheet<void>(
              context,
              (context) => ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  Text(name, style: T.titleL.copyWith(color: context.c.text)),
                  const SizedBox(height: 12),
                  Text(text, style: T.bodyS.copyWith(color: context.c.text2)),
                ],
              ),
              tall: true,
              width: 640,
            ),
          ),
      ],
    ),
  );
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final c = context.c, desk = isWide(context);
    Widget qa(String q, String a) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(q, style: T.titleM.copyWith(color: c.text)),
          const SizedBox(height: 4),
          Text(a, style: T.bodyM.copyWith(color: c.text2)),
        ],
      ),
    );
    Widget key(String k, String what) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: 170,
            child: Text(k, style: T.labelL.copyWith(color: c.text)),
          ),
          Expanded(
            child: Text(what, style: T.bodyM.copyWith(color: c.text2)),
          ),
        ],
      ),
    );
    return A4Page(
      bar: TopBar(t('about.help')),
      children: [
        qa(
          t('about.add'),
          t(desk ? 'about.addAnswer.wide' : 'about.addAnswer.phone'),
        ),
        qa(t('about.locked'), t('about.lockedAnswer')),
        qa(
          t('about.both'),
          t('about.bothAnswer'),
        ),
        qa(t('about.tabs'), t(desk ? 'about.tabsAnswer.wide' : 'about.tabsAnswer.phone')),
        qa(t('about.save'), t('about.saveAnswer')),
        qa(t('about.notes'), t('about.notesAnswer')),
        if (desk) ...[
          Heading(t('about.keys.heading')),
          key(t('about.keys.next'), t('about.keys.nextDoes')),
          key(t('about.keys.back'), t('about.keys.backDoes')),
          key(t('about.keys.ends'), t('about.keys.endsDoes')),
          key('T', t('about.keys.contentsDoes')),
          key('B', t('common.markPage')),
          key(t('about.keys.search'), t('about.keys.searchDoes')),
          key(t('about.keys.size'), t('about.keys.sizeDoes')),
          key('F11', t('about.keys.fullDoes')),
          key(t('about.keys.play'), t('about.keys.playDoes')),
          key(t('about.keys.skip'), t('about.keys.skipDoes')),
          key(t('about.keys.speed'), t('about.keys.speedDoes')),
          key(t('about.keys.open'), t('settings.library.addFiles')),
          key(t('about.keys.pages'), t('about.keys.pagesDoes')),
          key(t('about.keys.esc'), t('common.back')),
        ],
      ],
    );
  }
}
