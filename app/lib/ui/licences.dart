import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../data/lang.dart';
import '../motion/data.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'storage_settings.dart' show Waiting;
import 'widgets.dart';

typedef _Work = (String name, String file, String note);

const _mit = 'motion', _by = 'Copyright (c) 2026 Justin Finkelman. MIT licence.';

/// What the app is made with. Names and terms are never translated.
const _ours = <String, List<_Work>>{
  'motion': [
    ('Sakuga VFX', _mit, 'The Manga style is drawn after it. $_by https://github.com/finktheartist/sakuga-vfx'),
    ('Rubber Hose UI', _mit, 'The Cartoon style is made from it. $_by https://github.com/finktheartist/rubber-hose-ui'),
    ('Pixel Worlds', _mit, 'The Pixel quests are drawn after it. $_by https://github.com/finktheartist/pixel-worlds'),
    ('Cockpit UI', _mit, 'The Cockpit style is made from it. $_by https://github.com/finktheartist/cockpit-ui'),
    ('Soap Film UI', _mit, 'The Soap bubbles are drawn after it. $_by https://github.com/finktheartist/soap-film-ui'),
  ],
  'fonts': [
    ('Reddit Sans', 'fonts/OFL-RedditSans', 'The letters of the app, also in its condensed form.'),
    ('Literata', 'fonts/OFL-literata', 'For reading.'),
    ('Atkinson Hyperlegible', 'fonts/OFL-atkinsonhyperlegiblenext', 'For reading, made for eyes that find other letters hard.'),
    ('Noto Sans', 'fonts/OFL-NotoLetters', 'A few letters of Hausa, Igbo and Yorùbá.'),
    ('Knewave', 'knewave', 'The sound words with Latin letters are drawn with it.'),
    ('Reggae One', 'reggaeone', 'The Japanese sound words are drawn with it.'),
    ('Lucide', 'lucide', 'The icons.'),
  ],
  'voices': [
    ('Kitten TTS (the Quick voices)', 'apache', 'By KittenML. The weights are stored smaller; nothing else was changed. https://github.com/KittenML/KittenTTS'),
    ('Kokoro (the Natural voices)', 'apache', 'By hexgrad. On computers the weights are stored smaller; nothing else was changed. The English word list comes from Misaki, by the same author. https://huggingface.co/hexgrad/Kokoro-82M'),
    ('Supertonic 3 (the Worldwide voices)', '', 'By Supertone Inc., under the OpenRAIL-M licence, which has rules for its use. They are shown before the download, and the full text is at https://huggingface.co/Supertone/supertonic-3/blob/main/LICENSE'),
    ('Zipformer small, English (word matching)', '', 'Made with icefall by the k2-fsa project and learned from LibriSpeech. We know of no licence text of its own, so it is fetched from its makers and never passed on by us. https://github.com/k2-fsa/icefall'),
    ('Online punctuation, English', '', 'Published by the k2-fsa project. We know of no licence text of its own, so it is fetched from its makers and never passed on by us. https://github.com/k2-fsa/sherpa-onnx/releases/tag/punctuation-models'),
    ('sherpa-onnx', 'apache', 'Makes and hears speech on this device. https://github.com/k2-fsa/sherpa-onnx'),
    ('ONNX Runtime', '', 'Copyright (c) Microsoft Corporation. MIT License. https://github.com/microsoft/onnxruntime'),
  ],
  'parts': [
    ('PDFium', 'pdfium', 'Draws PDF pages. https://pdfium.googlesource.com/pdfium'),
    ('mpv and FFmpeg', 'lgpl', 'Plays audiobooks. Both are used unchanged, as separate library files. Their code is at https://github.com/mpv-player/mpv and https://ffmpeg.org'),
    ('libarchive', 'libarchive', ''),
    ('bzip2', 'bzip2', ''),
    ('LZMA SDK', '', 'Igor Pavlov placed the LZMA SDK in the public domain. https://7-zip.org/sdk.html'),
    ('Alice\'s Adventures in Wonderland', '', 'By Lewis Carroll, 1865. In the public domain.'),
  ],
};

class LicencesScreen extends StatefulWidget {
  const LicencesScreen({super.key});
  @override
  State<LicencesScreen> createState() => _LicencesScreenState();
}

class _LicencesScreenState extends State<LicencesScreen> {
  late final _rest = _packages();
  bool _open = false;

  /// What Flutter knows of: itself and the packages.
  static Future<List<(String, String)>> _packages() async {
    final by = <String, StringBuffer>{};
    await for (final e in LicenseRegistry.licenses) {
      final text = e.paragraphs.map((p) => p.text).join('\n\n');
      for (final n in e.packages) {
        (by[n] ??= StringBuffer()).write('$text\n\n');
      }
    }
    return [for (final n in by.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()))) (n, '${by[n]}')];
  }

  static Future<String> _text(_Work w) async => [if (w.$3.isNotEmpty) w.$3, if (w.$2.isNotEmpty) await rootBundle.loadString(w.$2.contains('/') ? 'assets/${w.$2}.txt' : 'assets/licences/${w.$2}.txt')].join('\n\n');

  Widget _row(BuildContext context, String name, Future<String> Function() text, {String? sub}) => A4Row(name, sub: sub, onTap: () {
        final all = text();
        openSheet<void>(
          context,
          (context) => ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
            Semantics(header: true, child: Text(name, style: T.titleL.copyWith(color: context.c.text))),
            const SizedBox(height: 12),
            FutureBuilder(
              future: all,
              builder: (context, f) => f.data == null ? const Column(children: [Waiting(width: .9), Waiting(width: .8), Waiting(width: .85)]) : SelectableText(f.data!, style: T.bodyS.copyWith(color: context.c.text2)),
            ),
          ]),
          tall: true,
          width: 640,
        );
      });

  /// The first sentence says who made it or what it is for.
  static String? _short(String note) => note.isEmpty ? null : note.split(RegExp(r'(?<=\.) ')).first;

  @override
  Widget build(BuildContext context) => A4Page(
        bar: TopBar(t('about.licences')),
        children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 4), child: Text(t('about.licences.thanks'), style: T.bodyM.copyWith(color: context.c.text2))),
          for (final MapEntry(key: group, value: all) in _ours.entries) ...[
            Heading(t('about.licences.$group')),
            for (final w in all) _row(context, w.$1, () => _text(w), sub: _short(w.$3)),
          ],
          const SizedBox(height: 16),
          FutureBuilder(
            future: _rest,
            builder: (context, f) {
              final all = f.data;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: all == null
                    ? const Waiting(height: 40, width: 1)
                    : FoldIt(t('about.licences.packages'), sub: t('about.licences.count', {'n': all.length}), open: _open, onTap: () => setState(() => _open = !_open), child: Column(children: [for (final (name, text) in all) _row(context, name, () async => text)])),
              );
            },
          ),
          const SizedBox(height: 24),
        ],
      );
}

/// A heading that opens what is under it.
class FoldIt extends StatelessWidget {
  const FoldIt(this.title, {super.key, this.sub, required this.open, required this.onTap, required this.child});
  final String title;
  final String? sub;
  final bool open;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Placed(
        Place.fold,
        FoldData(title, sub: sub, open: open, onTap: onTap, child: child),
        plain: (context, d) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(
            expanded: open,
            child: Tap(
              radius: 12,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: T.titleM.copyWith(color: context.c.text)),
                    if (sub != null) Text(sub!, style: T.bodyS.copyWith(color: context.c.text2)),
                  ])),
                  const SizedBox(width: 12),
                  A4Icon2(open ? A4Icons.chevronDown : A4Icons.chevronRight, context.c.text2, size: 20),
                ]),
              ),
            ),
          ),
          if (open) child,
        ]),
      );
}
