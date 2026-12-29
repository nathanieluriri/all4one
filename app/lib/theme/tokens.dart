import 'package:flutter/widgets.dart';

/// Every colour in the app comes from these tokens, named after the Figma
/// variables. Violet means reading, amber means listening.
@immutable
class A4Colors {
  const A4Colors({
    required this.dark,
    required this.canvas,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.text,
    required this.text2,
    required this.text3,
    required this.inverse,
    required this.icon,
    required this.accent,
    required this.onAccent,
    required this.accentBox,
    required this.onAccentBox,
    required this.line,
    required this.lineStrong,
    required this.track,
    required this.error,
    required this.success,
    required this.listen,
    required this.listenBox,
    required this.onListenBox,
    required this.listenBand,
    required this.listenText,
  });

  final bool dark;
  final Color canvas, surface, surface2, surface3;
  final Color text, text2, text3, inverse, icon;
  final Color accent, onAccent, accentBox, onAccentBox;
  final Color line, lineStrong, track;
  final Color error, success;
  final Color listen, listenBox, onListenBox, listenBand, listenText;

  static const scrim = Color(0xB80B0A0F);
  static const glass = Color(0xE018171F);
  static const badge = Color(0xB80B0A0F);

  static const night = A4Colors(
    dark: true,
    canvas: Color(0xFF0B0A0F),
    surface: Color(0xFF121118),
    surface2: Color(0xFF18171F),
    surface3: Color(0xFF211F2A),
    text: Color(0xFFF2F1F6),
    text2: Color(0xFFB4B1C2),
    text3: Color(0xFF8A8699),
    inverse: Color(0xFF0B0A0F),
    icon: Color(0xFFDAD8E3),
    accent: Color(0xFFA98BFF),
    onAccent: Color(0xFF1E1640),
    accentBox: Color(0xFF2F1D66),
    onAccentBox: Color(0xFFE4DBFF),
    line: Color(0xFF211F2A),
    lineStrong: Color(0xFF3D3A4B),
    track: Color(0xFF625E74),
    error: Color(0xFFFF7A7A),
    success: Color(0xFF5BD69B),
    listen: Color(0xFFFFC15C),
    listenBox: Color(0xFF3A2604),
    onListenBox: Color(0xFFFFD58A),
    listenBand: Color(0xFF20170A),
    listenText: Color(0xFFFFC15C),
  );

  /// For OLED screens. Not in the design file, where only two modes exist.
  static final black = A4Colors(
    dark: true,
    canvas: const Color(0xFF000000),
    surface: const Color(0xFF0B0A0F),
    surface2: const Color(0xFF121118),
    surface3: night.surface3,
    text: night.text,
    text2: night.text2,
    text3: night.text3,
    inverse: night.inverse,
    icon: night.icon,
    accent: night.accent,
    onAccent: night.onAccent,
    accentBox: night.accentBox,
    onAccentBox: night.onAccentBox,
    line: night.line,
    lineStrong: night.lineStrong,
    track: night.track,
    error: night.error,
    success: night.success,
    listen: night.listen,
    listenBox: night.listenBox,
    onListenBox: night.onListenBox,
    listenBand: night.listenBand,
    listenText: night.listenText, //
  );

  static const day = A4Colors(
    dark: false,
    canvas: Color(0xFFF8F7FB),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF2F1F6),
    surface3: Color(0xFFE9E7EF),
    text: Color(0xFF121118),
    text2: Color(0xFF3D3A4B),
    text3: Color(0xFF5E5A70),
    inverse: Color(0xFFFFFFFF),
    icon: Color(0xFF2C2A37),
    accent: Color(0xFF6E48DB),
    onAccent: Color(0xFFFFFFFF),
    accentBox: Color(0xFFE4DBFF),
    onAccentBox: Color(0xFF2F1D66),
    line: Color(0xFFE9E7EF),
    lineStrong: Color(0xFFB4B1C2),
    track: Color(0xFF8A8699),
    error: Color(0xFFD93A40),
    success: Color(0xFF1F9A62),
    listen: Color(0xFFF5A524),
    listenBox: Color(0xFFFFD58A),
    onListenBox: Color(0xFF3A2604),
    listenBand: Color(0xFFFBE8C8),
    listenText: Color(0xFF8A5A0B),
  );
}

abstract final class Dye {
  static const vermilion = Color(0xFFD9482B);
  static const navy = Color(0xFF1F4E8C);
  static const mustard = Color(0xFFE8C547);
  static const forest = Color(0xFF2E7D5B);
  static const paper = Color(0xFFF2E6D0);
  static const plum = Color(0xFF6B2D5C);
  static const teal = Color(0xFF0F6E78);
  static const ink = Color(0xFF1A1A1A);
  static const amber300 = Color(0xFFFFD58A);
  static const amber500 = Color(0xFFF5A524);
  static const amber700 = Color(0xFF8A5A0B);
}

class A4Theme extends InheritedWidget {
  const A4Theme({super.key, required this.colors, required super.child});
  final A4Colors colors;

  static A4Colors of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<A4Theme>()?.colors ?? A4Colors.night;

  @override
  bool updateShouldNotify(A4Theme old) => old.colors != colors;
}

extension A4Context on BuildContext {
  A4Colors get c => A4Theme.of(this);
}

abstract final class T {
  static const _even = TextLeadingDistribution.even;

  /// The letters of Hausa, Igbo and Yorùbá that our fonts lack, made by tool/letters.py.
  static const letters = ['Noto Letters'];

  static TextStyle _s(double size, double line, FontWeight w, double tracking, [String family = 'Reddit Sans']) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: letters,
    fontSize: size,
    height: line / size,
    fontWeight: w,
    letterSpacing: size * tracking / 100,
    leadingDistribution: _even,
    decoration: TextDecoration.none,
  );

  static final display = _s(34, 40, FontWeight.w700, -1.47);
  static final headline = _s(24, 30, FontWeight.w600, -1.04);
  static final titleL = _s(20, 26, FontWeight.w600, 0);
  static final titleM = _s(16, 22, FontWeight.w600, 0);
  static final titleS = _s(14, 20, FontWeight.w600, 0.714);
  static final bodyL = _s(16, 24, FontWeight.w400, 0);
  static final bodyM = _s(14, 20, FontWeight.w400, 0.714);
  static final bodyS = _s(12, 16, FontWeight.w400, 1.667);
  static final labelL = _s(14, 20, FontWeight.w500, 0.714);
  static final labelM = _s(12, 16, FontWeight.w500, 2.5);
  static final labelS = _s(11, 14, FontWeight.w600, 3.636);
  static final timer = _s(13, 16, FontWeight.w500, 1.538).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static final badge = _s(11, 14, FontWeight.w700, 4, 'Reddit Sans Condensed');
  static final readerBody = _s(18, 29, FontWeight.w400, 0);
  static final readerHeading = _s(26, 32, FontWeight.w700, -1.15);
  static final narration = _s(18, 36, FontWeight.w400, 0);
  static final lyrics = _s(24, 50, FontWeight.w600, 0);
}

abstract final class Gap {
  static const wide = 720.0;
  static const expanded = 1100.0;
}
