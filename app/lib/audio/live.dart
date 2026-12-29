import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show DateUtils;
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;

import '../buddy/buddy.dart';
import '../data/fmt.dart' as f;
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart' show Item;
import '../data/settings.dart';
import '../ui/covers.dart' show coverImage;
import 'player.dart';
import 'sound.dart';

/// Pictures and live notifications outside the app: the artwork of the player,
/// the buddy walking through the book on phones that can show it, and the daily
/// nudge to read.
class Live {
  Live(this.lib, this.settings, this.dir);
  final Library lib;
  final Settings settings;
  final String dir;
  static const _channel = MethodChannel('all4one/live');

  @visibleForTesting
  static bool? phone;
  static bool get _phone => phone ?? Platform.isAndroid;

  bool? _able;
  Future<bool> get able async => _able ??= Platform.isAndroid && (await _call<bool>('able') ?? false);

  Future<T?> _call<T>(String name, [Object? with$]) async {
    try {
      return await _channel.invokeMethod<T>(name, with$);
    } on PlatformException catch (e) {
      debugPrint('live: $e');
    } on MissingPluginException {
      return null;
    }
    return null;
  }

  /// Asks once, when the first book starts to play.
  Future<bool> ask({bool again = false}) async {
    if (!_phone || !again && settings.raw('notesAsked') == true) return true;
    settings.note('notesAsked', true);
    return await _call<bool>('ask') ?? false;
  }

  /// Calls [open] with the id of a book whose notification is tapped, now or to
  /// start the app.
  Future<void> listen(void Function(String id) open) async {
    if (!Platform.isAndroid) return;
    Future<void> look() async {
      if (await _call<String>('opened') case final id?) open(id);
    }

    _channel.setMethodCallHandler((call) async {
      if (call.method == 'tapped') await look();
    });
    await look();
  }

  bool get canTell => _phone;

  /// Asks for the permission to say when a book is ready. Only to be called when
  /// the reader taps "Tell me when it's ready".
  Future<bool> askToTell() async => canTell && await ask(again: true);

  /// One notification that opens [book] where it was left.
  Future<void> ready(Item book) async {
    if (!canTell) return;
    // Nothing about the books shows while the app has a lock.
    final hidden = settings.pinHash != null;
    await _call<void>('ready', {
      'id': book.id,
      'title': hidden ? t('live.readyHidden') : t('live.ready', {'book': lib.titleOf(book).title}),
      'text': t('live.readyText'),
      'channel': t('live.channel.ready'),
      'picture': hidden ? null : await artwork(lib.titleOf(book)),
      'colour': 0xFFF5A524.toSigned(32),
    });
  }

  /// One notification that something is ready or didn't work out. [text] is about a book.
  Future<void> tell(String title, String text) async {
    if (!canTell) return;
    await _call<void>('ready', {'title': title, 'text': settings.pinHash != null ? '' : text, 'channel': t('live.channel.ready'), 'colour': 0xFFF5A524.toSigned(32)});
  }

  Species? get _buddy => settings.buddyOn ? speciesOf(settings.buddy) : null;

  final _making = <String, Future<String>>{};
  Future<String> _file(String name, Future<ui.Image> Function() make) => _making[name] ??= _make(name, make).whenComplete(() {
        _making.remove(name);
      });

  Future<String> _make(String name, Future<ui.Image> Function() make) async {
    final file = File(p.join(dir, '$name.png'));
    if (!file.existsSync()) {
      final image = await make();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await file.parent.create(recursive: true);
      // Never leaves half a picture behind.
      final part = await File('${file.path}.part').writeAsBytes(data!.buffer.asUint8List(), flush: true);
      await part.rename(file.path);
      final old = [for (final f in file.parent.listSync().whereType<File>()) if (f.path != file.path) (f, f.statSync().modified)]..sort((a, b) => b.$2.compareTo(a.$2));
      for (final (f, _) in old.skip(40)) {
        f.deleteSync();
      }
    }
    return file.path;
  }

  /// The cover on a soft copy of itself, with the buddy listening beside it.
  Future<String> artwork(Item book) => _paint(book, 'art', const Size(560, 560));

  /// The same for the wide space of a reminder.
  Future<String> banner(Item book) => _paint(book, 'wide', const Size(1000, 500));

  Future<String> _paint(Item book, String kind, Size size) {
    final b = _buddy;
    final key = sha1.convert('5|$kind|${book.id}|${book.cover}|${book.title}|${b?.name}'.codeUnits).toString().substring(0, 16);
    return _file('$kind-$key', () async {
      final cover = await coverImage(book, 420), soft = await coverImage(book, 24);
      final sheet = b == null ? null : await buddyShelf.need(b);
      final rec = ui.PictureRecorder(), c = Canvas(rec), all = Offset.zero & size;
      final from = Rect.fromLTWH(0, 0, soft.width.toDouble(), soft.height.toDouble());
      c
        ..clipRect(all)
        ..saveLayer(all, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 26, sigmaY: 26, tileMode: TileMode.clamp))
        ..drawImageRect(soft, from, Rect.fromCenter(center: all.center, width: size.longestSide * 1.1, height: size.longestSide * 1.65), Paint()..filterQuality = FilterQuality.high)
        ..restore()
        ..drawRect(all, Paint()..color = const Color(0x59000000));
      final h = size.height * .84, w = h / 1.5, x = kind == 'wide' ? size.width * .30 : size.width * (b == null ? .5 : .45);
      final at = Rect.fromCenter(center: Offset(x, size.height * .49), width: w, height: h), round = RRect.fromRectAndRadius(at, Radius.circular(size.height * .035));
      c
        ..drawRRect(round.shift(Offset(0, size.height * .02)), Paint()
          ..color = const Color(0x8C000000)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, size.height * .03))
        ..save()
        ..clipRRect(round)
        ..drawImageRect(cover, Rect.fromLTWH(0, 0, cover.width.toDouble(), cover.height.toDouble()), at, Paint()..filterQuality = FilterQuality.high)
        ..restore();
      if (sheet != null) {
        final box = sheet.box('listen'), big = size.height * (kind == 'wide' ? .52 : .40) / max(box.width * .8, box.height);
        c
          ..save()
          ..translate(kind == 'wide' ? size.width * .73 : size.width * .985 - box.right * big, size.height * .955 - box.bottom * big * .4)
          ..scale(big);
        sheet.draw(c, 'listen', .05);
        c.restore();
      }
      cover.dispose();
      soft.dispose();
      return rec.endRecording().toImage(size.width.round(), size.height.round());
    });
  }

  /// The buddy by itself, for the bar it walks on.
  Future<String?> _walker() async {
    final b = _buddy;
    if (b == null) return null;
    if (await buddyShelf.need(b) == null) return null;
    return _file('walk-${b.name}-3', () async {
      final sheet = (await buddyShelf.need(b))!, box = sheet.box('walk'), k = 144 / box.width;
      final rec = ui.PictureRecorder(), c = Canvas(rec);
      c
        ..translate(-box.left * k, 72 - box.center.dy * k)
        ..scale(k);
      sheet.draw(c, 'walk', .1);
      return rec.endRecording().toImage(144, 144);
    });
  }

  String _shown = '', _where = '';
  DateTime _sent = DateTime(0);
  bool _up = false;

  /// Follows what is playing. Only the newest Android versions have a place for
  /// this, and on those it also sits in the status bar.
  Future<void> follow(Sound? s) async {
    if (!Platform.isAndroid) return;
    final book = s?.item == null ? null : lib.titleOf(s!.item!);
    if (s == null || book == null || !s.playing || !settings.liveProgress || !await able) return hide();
    final left = max(0, s.chapterLengthMs - s.chapterMs) / s.speed, minutes = (left / 60000).ceil();
    final parts = <int>[], total = s is Player ? s.total : 0;
    var at = (s.part * 1000).round();
    if (s is Player && s.chapters.length > 1 && s.chapters.length <= 40) {
      for (final c in s.chapters) {
        parts.add(((c.b - c.a) * 1000 / max(1, total)).round().clamp(1, 1000));
      }
      at = (parts.fold(0, (a, b) => a + b) * s.ms / max(1, total)).round();
    } else {
      parts.add(1000);
    }
    final where = s is Player ? t('live.chapter', {'n': s.chapterIndex + 1, 'all': s.chapters.length}) : s.line.isEmpty ? t('live.reading') : s.line;
    final title = s.heading, text = '$where · ${minutes < 2 ? t('live.leftMinute') : t('live.left', {'time': f.span(minutes * 60)})}';
    final key = '${Lang.code}|$title|$text|${at ~/ 4}|${_buddy?.name}';
    // Android drops the updates of an app that sends too many.
    final now = DateTime.now(), same = '$title|$where|${_buddy?.name}';
    if (_up && (key == _shown || same == _where && now.difference(_sent).inSeconds < 5)) return;
    _shown = key;
    _where = same;
    _sent = now;
    _up = true;
    final buddy = await _walker(), cover = await artwork(book);
    if (!_up) return;
    await _call<void>('show', {'title': title, 'text': text, 'short': t('live.short', {'n': minutes}), 'channel': t('live.channel.walk'), 'parts': parts, 'at': at, 'buddy': buddy, 'cover': cover, 'colour': 0xFFF5A524.toSigned(32)});
  }

  Future<void> hide() async {
    if (!_up) return;
    _up = false;
    await _call<void>('hide');
  }

  /// Keeps the daily nudge up to date with the book that was read last.
  Future<void> nudge() async {
    if (!Platform.isAndroid) return;
    final minute = settings.nudgeAt;
    if (minute == null) return _call<void>('nudge', const {'minute': null});
    final today = DateUtils.dateOnly(DateTime.now()), done = lib.sessions.any((s) => !s.start.isBefore(today));
    final now = lib.everything.where((i) => i.progress > 0 && !i.finished).toList()..sort((a, b) => (b.openedAt ?? b.addedAt).compareTo(a.openedAt ?? a.addedAt));
    // Nothing about the books shows while the app has a lock.
    final book = settings.pinHash != null ? null : now.firstOrNull, who = _buddy?.title;
    await _call<void>('nudge', {
      'minute': minute,
      'done': done,
      'title': who == null ? t('live.nudge.title') : t('live.nudge.buddy', {'buddy': who}),
      'text': book == null ? t('live.nudge.text') : t('live.nudge.book', {'book': book.title, 'percent': f.percent(book.progress)}),
      'picture': book == null ? null : await banner(book),
      'icon': await _walker(),
      'channel': t('live.channel.nudge'),
    });
  }
}
