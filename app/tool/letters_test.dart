import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:all4one/theme/tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws the letters of tool/letters.py in every font and weight of the app:
/// OUT=/tmp/letters.png flutter test tool/letters_test.dart
void main() {
  testWidgets('sheet', (t) async {
    await t.runAsync(() async {
      for (final f in jsonDecode(await rootBundle.loadString('FontManifest.json')) as List<dynamic>) {
        final load = FontLoader(f['family'] as String);
        for (final a in f['fonts'] as List<dynamic>) {
          load.addFont(rootBundle.load(a['asset'] as String));
        }
        await load.load();
      }
    });
    const text = 'ɓ ɗ ƙ ƴ Ɓ Ɗ Ƙ Ƴ ẹ ọ ṣ ị ụ ṅ Ẹ Ọ Ṣ Ị Ụ Ṅ ₦ ŋ ḿ n\u0300 à á è é ẹ\u0301 ọ\u0300  Ƙarfi ɗan Ọnọdụ Ẹ káàbọ̀, ọ̀rẹ́! Ń gbé';
    const kinds = [
      ('Reddit Sans', [400, 500, 600, 700], false), ('Reddit Sans', [400, 700], true), ('Reddit Sans Condensed', [500, 700, 800], false), //
      ('Literata', [400, 700], false), ('Literata', [400, 700], true), ('Atkinson Hyperlegible', [400, 700], false), ('Atkinson Hyperlegible', [400, 700], true),
    ];
    t.view
      ..physicalSize = const Size(2000, 1240)
      ..devicePixelRatio = 1;
    final shot = GlobalKey();
    await t.pumpWidget(RepaintBoundary(
      key: shot,
      child: ColoredBox(
        color: A4Colors.day.canvas,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (family, weights, slant) in kinds)
              for (final w in weights) ...[
                Text('$family $w${slant ? ' italic' : ''}', style: T.bodyS.copyWith(color: A4Colors.day.text3)),
                Text(text, maxLines: 1, style: TextStyle(fontFamily: family, fontFamilyFallback: T.letters, fontSize: 32, height: 1.6, fontWeight: FontWeight.values[w ~/ 100 - 1], fontStyle: slant ? FontStyle.italic : null, color: A4Colors.day.text)),
              ],
          ]),
        ),
      ),
    ));
    final image = await t.runAsync(() => (shot.currentContext!.findRenderObject()! as dynamic).toImage() as Future<ui.Image>);
    final png = await t.runAsync(() => image!.toByteData(format: ui.ImageByteFormat.png));
    File(Platform.environment['OUT']!).writeAsBytesSync(png!.buffer.asUint8List());
  });
}
