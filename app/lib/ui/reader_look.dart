import '../data/settings.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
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

const pageThemes = {'app': 'Same as the app', 'light': 'Light', 'sepia': 'Sepia', 'dark': 'Dark', 'black': 'True black'};
const readerFonts = {'Reddit Sans': 'Reddit Sans', 'Literata': 'Literata', 'Atkinson Hyperlegible': 'Atkinson Hyperlegible', 'book': 'The book\'s own style'};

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
        'Call me Ishmael. Some years ago, never mind how long precisely, having little or no money in my purse, I thought I would sail about a little.',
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
              child: Text(name, style: T.bodyM.copyWith(color: c.text2)),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Row(
              children: [
                for (final (k, name) in const [('app', 'App'), ('light', 'Light'), ('sepia', 'Sepia'), ('dark', 'Dark'), ('black', 'Black')])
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
                          Text(name, style: T.labelM.copyWith(color: s.readerTheme == k ? c.text : c.text2)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          A4Row(
            'Font',
            icon: A4Icons.type,
            value: readerFonts[s.readerFont],
            onTap: () async {
              final v = await pickOne(context, 'Font', readerFonts, s.readerFont);
              if (v != null) s.set('readerFont', v);
            },
          ),
          line('Size', (v) => '${v.round()}', s.readerSize, 12, 36, 24, (v) => s.set('readerSize', v.roundToDouble())),
          line('Line height', (v) => v.toStringAsFixed(2), s.readerLine, 1.2, 2.2, 20, (v) => s.set('readerLine', double.parse(v.toStringAsFixed(2)))),
          line('Paragraphs', (v) => '${(v * 100).round()}%', s.readerGap, 0, 2, 8, (v) => s.set('readerGap', v)),
          line('Margins', (v) => '${v.round()}', s.readerMargin, 8, 72, 16, (v) => s.set('readerMargin', v)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Seg(const {PageStyle.paged: 'Pages', PageStyle.scroll: 'Scroll'}, s.readerStyle, (v) => s.set('readerStyle', v.name)),
          ),
          A4Row(
            'Even edges',
            icon: A4Icons.fileText,
            sub: 'Stretches lines to the same width',
            on: s.readerJustify,
            onTap: () => s.set('readerJustify', !s.readerJustify),
          ),
          if (MediaQuery.sizeOf(context).width >= Gap.wide)
            A4Row('Two pages when wide', icon: A4Icons.columns2, on: s.readerTwoPage, onTap: () => s.set('readerTwoPage', !s.readerTwoPage)),
        ],
      );
    },
  );
}
