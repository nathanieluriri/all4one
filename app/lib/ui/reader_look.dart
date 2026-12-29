import '../data/lang.dart';
import '../data/settings.dart';
import '../motion/data.dart' show ToggleData;
import '../motion/fx.dart' show FxRole;
import '../motion/style.dart' show Motion;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'daylight.dart';
import 'widgets.dart';

/// Colours of the page being read, which can differ from the rest of the app.
class PageInk {
  const PageInk(this.paper, this.text, this.quiet, this.link, this.dark);
  final Color paper, text, quiet, link;
  final bool dark;

  static const sepia = PageInk(Color(0xFFF4E8D3), Color(0xFF3B2C1A), Color(0xFF6E5A41), Color(0xFF6E48DB), false);
  static const light = PageInk(Color(0xFFFFFFFF), Color(0xFF121118), Color(0xFF5E5A70), Color(0xFF6E48DB), false);
  static const dark$ = PageInk(Color(0xFF0B0A0F), Color(0xFFF2F1F6), Color(0xFF8A8699), Color(0xFFA98BFF), true);
  static const black = PageInk(Color(0xFF000000), Color(0xFFDAD8E3), Color(0xFF8A8699), Color(0xFFA98BFF), true);

  static PageInk of(BuildContext context, String name) => switch (name) {
    'light' => light,
    'sepia' => sepia,
    'dark' => dark$,
    'black' => black,
    _ => PageInk(context.c.canvas, context.c.text, context.c.text3, context.c.accent, context.c.dark),
  };
}

Map<String, String> get pageThemes => {'app': t('look.sameAsApp'), 'light': t('look.light'), 'sepia': t('look.sepia'), 'dark': t('look.dark'), 'black': t('look.trueBlack')};
Map<String, String> get readerFonts => {'Reddit Sans': 'Reddit Sans', 'Literata': 'Literata', 'Atkinson Hyperlegible': 'Atkinson Hyperlegible', 'book': t('look.ownStyle')};

/// What the page looks like with the settings as they are.
class LookPreview extends StatelessWidget {
  const LookPreview({super.key});
  @override
  Widget build(BuildContext context) {
    final s = app.settings, ink = PageInk.of(context, s.readerTheme);
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      padding: EdgeInsets.symmetric(horizontal: s.readerMargin, vertical: 16),
      decoration: BoxDecoration(
        color: ink.paper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.c.lineStrong),
      ),
      child: Text(
        t('look.sample'),
        textAlign: s.readerJustify ? TextAlign.justify : TextAlign.start,
        style: TextStyle(
          fontFamily: s.readerFont == 'book' ? 'Literata' : s.readerFont,
          fontFamilyFallback: T.letters,
          fontSize: s.readerSize,
          height: s.readerLine,
          color: ink.text,
          fontWeight: FontWeight.w400,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

/// The bulb over the colours of the page. Pulled, it makes the page day or night, the way that was the last time.
class PageLight extends StatelessWidget {
  const PageLight({super.key});

  void _flip(BuildContext bulb, bool day) {
    final s = app.settings, box = bulb.findRenderObject()! as RenderBox, last = s.raw(day ? 'dayPage' : 'nightPage') as String? ?? 'app';
    spreadLight(bulb, box.localToGlobal(box.size.center(Offset.zero)), () {
      s
        ..note(day ? 'nightPage' : 'dayPage', s.readerTheme)
        ..set('readerTheme', PageInk.of(bulb, last).dark == day ? (day ? 'light' : 'dark') : last);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: app.settings, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final day = !PageInk.of(context, app.settings.readerTheme).dark;
    if (Motion.of(context).at(Place.dayNight) == null) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: Row(children: [
        SizedBox(
          width: 164,
          child: Builder(builder: (bulb) => Placed(Place.dayNight, ToggleData(day, label: t('look.bulb'), role: FxRole.listen, onChanged: (v) => _flip(bulb, v)), plain: (_, _) => const SizedBox())),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(t(day ? 'look.bulbDay' : 'look.bulbNight'), style: T.bodyM.copyWith(color: context.c.text2))),
      ]),
    );
  }
}

class LookControls extends StatelessWidget {
  const LookControls({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.settings,
    builder: (context, _) {
      final s = app.settings, c = context.c;
      Widget line(String name, String Function(double) say, double v, double min, double max, int steps, void Function(double) set) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Padding(padding: const EdgeInsets.only(right: 6), child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(name, style: T.bodyM.copyWith(color: c.text2)))),
            ),
            Expanded(
              child: A4Slider(value: v.clamp(min, max), min: min, max: max, steps: steps, label: name, say: say, onChanged: set),
            ),
            SizedBox(
              width: 44,
              child: Text(
                say(v),
                textAlign: TextAlign.end,
                style: T.timer.copyWith(color: c.text2),
              ),
            ),
          ],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageLight(),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Row(
              children: [
                for (final (k, name) in [('app', t('look.app')), ('light', t('look.light')), ('sepia', t('look.sepia')), ('dark', t('look.dark')), ('black', t('look.black'))])
                  Expanded(
                    child: Tap(
                      radius: 12,
                      label: pageThemes[k],
                      selected: s.readerTheme == k,
                      onTap: () => s.set('readerTheme', k),
                      child: Column(
                        children: [
                          Container(
                            height: 48,
                            margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: PageInk.of(context, k).paper,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: s.readerTheme == k ? c.accent : c.lineStrong, width: s.readerTheme == k ? 2 : 1),
                            ),
                            child: Text('Aa', style: T.titleM.copyWith(color: PageInk.of(context, k).text)),
                          ),
                          FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: T.labelM.copyWith(color: s.readerTheme == k ? c.text : c.text2))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          A4Row(
            t('look.font'),
            icon: A4Icons.type,
            value: readerFonts[s.readerFont],
            onTap: () async {
              final v = await pickOne(context, t('look.font'), readerFonts, s.readerFont);
              if (v != null) s.set('readerFont', v);
            },
          ),
          line(t('look.size'), (v) => '${v.round()}', s.readerSize, 12, 36, 24, (v) => s.set('readerSize', v.roundToDouble())),
          line(t('look.lineHeight'), (v) => v.toStringAsFixed(2), s.readerLine, 1.2, 2.2, 20, (v) => s.set('readerLine', double.parse(v.toStringAsFixed(2)))),
          line(t('look.paragraphs'), (v) => '${(v * 100).round()}%', s.readerGap, 0, 2, 8, (v) => s.set('readerGap', v)),
          line(t('look.margins'), (v) => '${v.round()}', s.readerMargin, 8, 72, 16, (v) => s.set('readerMargin', v)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Seg({PageStyle.paged: t('look.pages'), PageStyle.scroll: t('look.scroll')}, s.readerStyle, (v) => s.set('readerStyle', v.name)),
          ),
          A4Row(
            t('look.evenEdges'),
            icon: A4Icons.fileText,
            sub: t('look.evenEdgesSub'),
            on: s.readerJustify,
            onTap: () => s.set('readerJustify', !s.readerJustify),
          ),
          if (MediaQuery.sizeOf(context).width >= Gap.wide)
            A4Row(t('look.twoPages'), icon: A4Icons.columns2, on: s.readerTwoPage, onTap: () => s.set('readerTwoPage', !s.readerTwoPage)),
        ],
      );
    },
  );
}
