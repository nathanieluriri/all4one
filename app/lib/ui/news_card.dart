import 'dart:async';

import '../data/lang.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'about_screen.dart' show appVersion;
import 'app.dart';
import 'language_page.dart';
import 'motion_settings.dart';
import 'shell.dart';
import 'voice_sheet.dart';
import 'widgets.dart';

/// Tells who had books before this version what is new. Once closed it never comes back.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) {
        final s = app.settings, c = context.c;
        if (s.raw('welcomed') != true || s.raw('newsSeen') != null) return const SizedBox.shrink();
        final low = MediaQuery.sizeOf(context).height < 480;
        final buttons = [
          for (final (text, icon, look, open) in [
            (t('news.language'), A4Icons.globe, Look.tonal, () => goTo(const LanguagePage())),
            (t('news.animations'), A4Icons.sparkles, Look.tonal, () => goTo(const MotionSettings())),
            (t('news.voice'), A4Icons.audioLines, Look.listenTonal, () => unawaited(openSheet<void>(context, (_) => const VoiceSheet(), tall: true))),
          ])
            A4Button(text, open, icon: icon, look: look),
        ];
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          padding: EdgeInsets.fromLTRB(16, low ? 2 : 6, 6, low ? 6 : 14),
          decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Semantics(header: true, child: Text(t('news.title'), style: T.titleM.copyWith(color: c.text)))),
              IconBtn(A4Icons.x, t('news.close'), () => s.set('newsSeen', appVersion), size: 20, color: c.text2),
            ]),
            if (low)
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final b in buttons) Padding(padding: const EdgeInsets.only(right: 8), child: b)]))
            else ...[
              Padding(padding: const EdgeInsets.only(right: 10), child: Text(t('news.line'), style: T.bodyM.copyWith(color: c.text2))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: buttons),
            ],
          ]),
        );
      });
}
