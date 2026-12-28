import 'dart:io';

import 'package:all4one/data/db.dart';
import 'package:all4one/data/library.dart';
import 'package:all4one/data/models.dart';
import 'package:all4one/data/settings.dart';
import 'package:all4one/data/sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final folder = <String, String>{};
  (Library, Sync) device(String name) {
    final store = Store(':memory:'), set = Settings(store);
    final lib = Library(store, Directory.systemTemp.path, set);
    set
      ..set('proPreview', true)
      ..set('syncFolder', 'x')
      ..set('deviceName', name);
    return (lib, Sync(lib, set, read: (_) async => {...folder}, write: (_, n, t) async => folder[n] = t));
  }

  Item book(String id, String hash) => Item(id: id, kind: Kind.pdf, fmt: 'pdf', title: 'The Time Machine', author: 'H. G. Wells', addedAt: DateTime(2026))
    ..hash = hash
    ..units = 240;

  test('two devices share places, marks, sessions and tabs, and ask before moving', () async {
    final (phone, a) = device('phone');
    final (tablet, b) = device('tablet');
    final p = book('p1', 'h'), t = book('t1', 'h');
    phone.add(p);
    tablet.add(t);
    phone.moveTo(p, place: {'page': 117}, progress: .49, unit: 117);
    phone.addTab('To review').items.add(p.id);
    phone.saveTabs();
    await a.run();
    await b.run();
    expect(t.place, {'page': 117}, reason: 'a book never opened here takes the place over');
    expect(tablet.tabs.last.name, 'To review');
    expect(tablet.tabs.last.items, {'t1'});

    await Future<void>.delayed(const Duration(milliseconds: 5));
    tablet.moveTo(t, place: {'page': 209}, progress: .88, unit: 209);
    final mark = Saved(id: 'm', item: 't1', kind: MarkKind.highlight, place: {'page': 3}, at: .1, text: 'Time', createdAt: DateTime.now());
    tablet
      ..putSaved(mark)
      ..addSession(Session(id: 's', item: 't1', fmt: 'pdf', act: Act.read, start: DateTime.now(), seconds: 600, from: .49, to: .88, device: tablet.settings.deviceId));
    await b.run();
    await a.run();
    expect(p.place, {'page': 117}, reason: 'nothing moves before the answer');
    expect(a.ahead.single.device, 'tablet');
    expect(phone.savedIn(p).single.text, 'Time');
    expect(phone.sessions.single.item, 'p1');
    a.take(a.ahead.single);
    expect(p.place, {'page': 209});

    tablet.dropSaved(mark);
    await b.run();
    await a.run();
    expect(phone.savedIn(p), isEmpty);
    expect(a.ahead, isEmpty);
  });

  test('staying put is remembered until the other device moves again', () async {
    folder.clear();
    final (phone, a) = device('phone');
    final (tablet, b) = device('tablet');
    final p = book('p1', 'h'), t = book('t1', 'h');
    phone
      ..add(p)
      ..moveTo(p, place: {'page': 10}, progress: .04, unit: 10);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    tablet
      ..add(t)
      ..moveTo(t, place: {'page': 100}, progress: .4, unit: 100);
    await b.run();
    await a.run();
    a.stay(a.ahead.single);
    await a.run();
    expect(a.ahead, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    tablet.moveTo(t, place: {'page': 120}, progress: .5, unit: 120);
    await b.run();
    await a.run();
    expect(a.ahead.single.place, {'page': 120});
  });
}
