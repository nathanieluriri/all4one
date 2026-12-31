import 'dart:io';

import 'package:all4one/data/models.dart';
import 'package:all4one/motion/stage.dart';
import 'package:all4one/motion/style.dart';
import 'package:all4one/theme/tokens.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/item_actions.dart';
import 'package:all4one/ui/sync_screen.dart';
import 'package:all4one/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every place to write in stays in sight when the keyboard comes up.
void main() {
  late Directory dir;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4keys');
    app = App.open(dir.path);
    app.settings
      ..set('proPreview', true)
      ..set('syncFolder', '/x');
    app.lib.add(Item(id: 'b', kind: Kind.ebook, fmt: 'epub', title: 'A book', author: 'Someone', addedAt: DateTime.now()));
  });
  tearDown(() {
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  const keys = 330.0;
  Future<void> check(WidgetTester t, Size size, Widget home, void Function(BuildContext)? then) async {
    t.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(A4Theme(
      colors: A4Colors.night,
      child: MaterialApp(navigatorKey: app.navigator, builder: (_, child) => MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))), home: Material(child: home)),
    ));
    await t.pump(const Duration(seconds: 1));
    then?.call(t.element(find.byWidget(home)));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    var n = 0;
    final seen = <EditableTextState>{};
    for (var tries = 0; tries < 24; tries++) {
      final next = find.byType(EditableText).hitTestable().evaluate().map((e) => (e as StatefulElement).state as EditableTextState).where((e) => !seen.contains(e)).firstOrNull;
      if (next == null) {
        final list = find.byType(ListView).hitTestable();
        if (list.evaluate().isEmpty) break;
        await t.drag(list.last, const Offset(0, -150), warnIfMissed: false);
        await t.pump(const Duration(seconds: 1));
        continue;
      }
      seen.add(next);
      final state = next;
      state.widget.focusNode.requestFocus();
      await t.pump(const Duration(milliseconds: 300));
      t.view.viewInsets = const FakeViewPadding(bottom: keys);
      for (var k = 0; k < 8; k++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(state.mounted, isTrue, reason: 'field $n was thrown away');
      final caret = state.renderEditable.localToGlobal(state.renderEditable.getLocalRectForCaret(state.textEditingValue.selection.extent).center);
      expect(caret.dy, inInclusiveRange(0, size.height - keys), reason: 'field $n');
      n++;
      t.view.viewInsets = FakeViewPadding.zero;
      state.widget.focusNode.unfocus();
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(n, greaterThan(0));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  }

  const blank = SizedBox.expand();
  final places = <String, (Widget, void Function(BuildContext)?)>{
    'the name of the device': (const SyncScreen(), null),
    'a field at the end of a page': (A4Page(bar: const SizedBox(height: 56), children: [const SizedBox(height: 540), Field(controller: TextEditingController(text: 'x'))]), null),
    'a question': (blank, (c) => askText(c, 'Name', text: 'Phone')),
    'the details of a book': (blank, (c) => openSheet<void>(c, (_) => EditDetails(app.lib['b']!), tall: true, share: .7)),
    'a note': (blank, (c) => openSheet<void>(c, (_) => Material(child: Field(controller: TextEditingController(), lines: 6, auto: true)), tall: true)),
  };
  for (final e in places.entries) {
    for (final size in const [Size(360, 797), Size(360, 640)]) {
      testWidgets('${e.key}, ${size.height.round()} high', (t) => check(t, size, e.value.$1, e.value.$2));
    }
  }

  testWidgets('the whole panel of the name stands over the keyboard', (t) async {
    t.view
      ..physicalSize = const Size(360, 797)
      ..devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(A4Theme(colors: A4Colors.night, child: MaterialApp(builder: (_, child) => MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!))), home: const Material(child: SyncScreen()))));
    await t.pump(const Duration(seconds: 1));
    final field = find.byType(TextField, skipOffstage: false);
    if (field.hitTestable().evaluate().isEmpty) await t.drag(find.byType(ListView).first, const Offset(0, -200));
    await t.pump(const Duration(seconds: 1));
    t.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.requestFocus();
    t.view.viewInsets = const FakeViewPadding(bottom: keys);
    for (var k = 0; k < 8; k++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getRect(field).bottom, lessThan(797 - keys - 25));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 3));
  });
}
