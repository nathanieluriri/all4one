import 'dart:io';

import 'package:all4one/motion/controls.dart';
import 'package:all4one/motion/kit.dart';
import 'package:all4one/theme/icons.g.dart';
import 'package:all4one/ui/app.dart';
import 'package:all4one/ui/widgets.dart' hide MenuItem, Look;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';

/// What opens over a page wears its control too: the answer is there at once, and the control has its time to leave.
void main() {
  late Directory dir;
  final before = {...controls};
  setUp(() {
    dir = Directory.systemTemp.createTempSync('a4routes');
    app = App.open(dir.path);
    controls['manga.dialog'] = Control(Style.manga, 'dialog', leave: .4, skins: [Skin<DialogData>((d) => Center(child: SizedBox(width: d.width, child: _Shows('card', d.leaving, d.child))))]);
    controls['manga.select'] = Control(Style.manga, 'select', leave: .4, skins: [
      Skin<MenuData>((d) => Stack(children: [
            Positioned(
              left: d.from.left,
              top: d.from.bottom,
              child: _Shows('menu', d.leaving, Column(children: [for (final m in d.items) GestureDetector(onTap: () => d.onPick(m), child: Text(m.label))])),
            ),
          ])),
    ]);
    controls['manga.toast'] = Control(Style.manga, 'toast', leave: .4, skins: [Skin<NoteData>((d) => _Shows('note', d.leaving, Column(mainAxisSize: MainAxisSize.min, children: [Text(d.text), if (d.action != null) GestureDetector(onTap: d.onAction, child: Text(d.action!))])))]);
    controls['manga.tooltip'] = Control(Style.manga, 'tooltip', leave: .3, skins: [Skin<TipData>((d) => Stack(children: [Positioned(left: d.from.left, top: d.from.top - 30, child: _Shows('tip', d.leaving, Text(d.text)))]))]);
    app.settings.set('motionPlaces', {'tip': 'manga.tooltip'});
  });
  tearDown(() {
    controls.addAll(before);
    app.store.close();
    dir.deleteSync(recursive: true);
  });

  Widget frame(Widget child, {bool less = false}) => A4Theme(
        colors: A4Colors.night,
        child: MaterialApp(
          navigatorKey: app.navigator,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: less), child: MotionScope(settings: app.settings, child: FxOverlay(child: NoteLayer(child: child!)))),
          home: Material(child: Center(child: child)),
        ),
      );

  for (final less in [false, true]) {
    testWidgets('a dialog${less ? ', with less motion' : ''}', (t) async {
      bool? got;
      var under = 0;
      await t.pumpWidget(frame(Builder(builder: (context) => Column(children: [A4Button('Ask', () async => got = await confirm(context, title: 'Sure?', body: 'Really.', yes: 'Yes')), A4Button('Under', () => under++)])), less: less));
      await t.tap(find.text('Ask'));
      await t.pump();
      expect(find.text('card here'), findsOneWidget);
      expect(find.text('Sure?'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Yes'));
      await t.pump();
      expect(got, isTrue);
      await t.pump();
      expect(find.text('card leaving'), less ? findsNothing : findsOneWidget);
      // The page below hears taps again while the card is on its way out.
      await t.tap(find.text('Under'));
      expect(under, 1);
      await t.pump(const Duration(milliseconds: 420));
      await t.pump();
      expect(find.text('Sure?'), findsNothing);
      await t.pumpAndSettle();
    });
  }

  testWidgets('a menu, beside what opened it', (t) async {
    var did = '';
    await t.pumpWidget(frame(MoreBtn(() => [MenuItem('Share', A4Icons.share, () => did = 'share'), MenuItem('Delete', A4Icons.trash2, () => did = 'delete', danger: true)])));
    final from = t.getRect(find.byType(IconBtn));
    await t.tap(find.byType(IconBtn));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(t.getTopLeft(find.text('menu here')).dy, closeTo(from.bottom, 1));
    await t.tap(find.text('Delete'));
    await t.pump();
    expect(did, 'delete');
    await t.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
    await t.tap(find.byType(IconBtn));
    await t.pump(const Duration(milliseconds: 20));
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.text('Share'), findsNothing);
  });

  testWidgets('a short note comes, is answered and goes', (t) async {
    var undone = false;
    await t.pumpWidget(frame(const SizedBox()));
    showNote('Deleted', action: 'Undo', onAction: () => undone = true);
    await t.pump();
    expect(find.text('note here'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pump();
    expect(undone, isTrue);
    expect(find.text('note leaving'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 450));
    expect(find.text('Deleted'), findsNothing);
    showNote('One');
    await t.pump();
    showNote('Two');
    await t.pump();
    expect(find.text('One'), findsNothing);
    expect(find.text('Two'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Two'), findsNothing);
  });

  testWidgets('a hint for the mouse', (t) async {
    await t.pumpWidget(frame(IconBtn(A4Icons.share, 'Share it', () {})));
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(t.getCenter(find.byType(IconBtn)));
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 20));
    expect(find.text('Share it'), findsOneWidget);
    expect(find.text('tip here'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await t.pumpAndSettle();
    expect(find.text('Share it'), findsNothing);
  });
}

class _Shows extends StatelessWidget {
  const _Shows(this.name, this.leaving, this.child);
  final String name;
  final ValueListenable<bool> leaving;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [ValueListenableBuilder(valueListenable: leaving, builder: (_, gone, _) => Text('$name ${gone ? 'leaving' : 'here'}')), child]);
}
