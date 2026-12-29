import 'dart:convert';
import 'dart:io';

import 'package:all4one/data/lang.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/found.dart';
import 'package:all4one/ui/marks_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4lang');
    app = App.open(dir.path);
    Lang.put('fr', jsonEncode({
      'common.page': 'Page numéro {n}', 'marks.bookmarks': 'Signets', //
      'pdf.notFound': 'Rien pour « {words} ». Les pages scannées sont sans texte',
    }));
  });
  tearDown(() async {
    await Lang.use('en');
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child) => A4Theme(colors: A4Colors.night, child: MaterialApp(home: Material(child: child)));

  testWidgets('a page bookmark follows the language, whatever it was called when it was set', (t) async {
    final comic = Item(id: 'c', kind: Kind.comic, fmt: 'cbz', title: 'Comic', addedAt: DateTime(2026));
    app.lib.add(comic);
    app.lib.putSaved(Saved(id: 's', item: 'c', kind: MarkKind.bookmark, place: {'page': 4}, at: .5, text: 'Page 5', createdAt: DateTime(2026)));
    await t.pumpWidget(frame(MarksSheet(comic)));
    expect(find.text('Page 5'), findsOneWidget);
    await Lang.use('fr');
    await t.pump();
    expect((find.text('Page 5').evaluate().length, find.text('Page numéro 5').evaluate().length, find.text('Signets').evaluate().length), (0, 1, 1));
  });

  testWidgets('where some pages hold no text, a search that finds nothing says so in one sentence', (t) async {
    Widget panel() => frame(FindPanel<int>(hint: 'Search', none: 'pdf.notFound', search: (f) async => f.hollow = true, ahead: (_) => true, idle: const []));
    await t.pumpWidget(panel());
    await t.enterText(find.byType(TextField), 'whale');
    await t.pump(const Duration(milliseconds: 300));
    await t.pump();
    expect(find.text('Nothing found for “whale”. Scanned pages hold no text'), findsOneWidget);
    await Lang.use('fr');
    await t.pump();
    expect(find.text('Rien pour « whale ». Les pages scannées sont sans texte'), findsOneWidget);
  });
}
