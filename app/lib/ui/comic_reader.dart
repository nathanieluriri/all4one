import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../audio/sound.dart';
import '../data/lang.dart';
import '../data/library.dart';
import '../data/models.dart';
import '../formats/comic.dart';
import '../motion/haptics.dart';
import '../platform/files.dart';
import '../platform/awake.dart';
import '../platform/window.dart';
import '../reader/comic_page.dart';
import '../reader/document.dart' show chapterName;
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'keys_card.dart';
import 'marks_sheet.dart';
import 'open.dart';
import 'reader_chrome.dart';
import 'settings_screen.dart' show comicLayouts, comicModes, comicScales;
import 'soon.dart';
import 'widgets.dart';

Map<String, String> get _zones => {'sides': t('comic.zonesSides'), 'forward': t('comic.zonesForward'), 'off': t('common.off')};
Map<String, String> get _backs => {'ink': t('comic.backGrey'), 'black': t('look.black'), 'white': t('comic.backWhite')};
const _whole = Rect.fromLTWH(0, 0, 1, 1);

/// How one comic is shown: its own choices first, then the defaults.
class ComicLook {
  ComicLook(this.item);
  final Item item;
  Map<String, dynamic> get _own => (item.extra['comic'] as Map?)?.cast<String, dynamic>() ?? {};
  bool get changed => _own.isNotEmpty;

  T _get<T>(String key, T or) => _own[key] is T ? _own[key] as T : or;
  void set(String key, Object? v) {
    item.extra['comic'] = {..._own, key: ?v}..removeWhere((k, x) => x == null || (k == key && v == null));
    app.lib.store.putItem(item);
  }

  void clear() {
    item.extra.remove('comic');
    app.lib.store.putItem(item);
  }

  String get mode => _get('mode', item.extra['mode'] as String? ?? app.settings.comicMode);
  String get layout => _get('layout', app.settings.comicLayout);
  String get scale => _get('scale', app.settings.comicScale);
  bool get crop => _get('crop', app.settings.comicCrop);
  bool get awake => _get('awake', app.settings.comicAwake);
  String get zones => _get('zones', app.settings.tapZones);
  bool get panels => _get('panels', false);
  double get light => (_own['light'] as num?)?.toDouble() ?? 1;
  double get contrast => (_own['contrast'] as num?)?.toDouble() ?? 1;
  double get warmth => (_own['warmth'] as num?)?.toDouble() ?? 0;
  bool get grey => _get('grey', false);
  bool get invert => _get('invert', false);
  bool get rtl => mode == 'rtl';
  bool get webtoon => mode == 'webtoon';

  ColorFilter? get filter {
    if (light == 1 && contrast == 1 && warmth == 0 && !grey && !invert) return null;
    var m = <double>[1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
    List<double> mul(List<double> a, List<double> b) => [
          for (var r = 0; r < 4; r++)
            for (var c = 0; c < 5; c++) (c == 4 ? a[r * 5 + 4] : 0) + [for (var k = 0; k < 4; k++) a[r * 5 + k] * b[k * 5 + c]].fold(0.0, (x, y) => x + y),
        ];
    if (grey) m = mul([.3, .59, .11, 0, 0, .3, .59, .11, 0, 0, .3, .59, .11, 0, 0, 0, 0, 0, 1, 0], m);
    if (invert) m = mul([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0], m);
    final k = contrast, o = 127.5 * (1 - k);
    m = mul([k, 0, 0, 0, o, 0, k, 0, 0, o, 0, 0, k, 0, o, 0, 0, 0, 1, 0], m);
    final g = light * (1 - warmth * .14), b = light * (1 - warmth * .5);
    m = mul([light, 0, 0, 0, 0, 0, g, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, 1, 0], m);
    return ColorFilter.matrix(m);
  }
}

class ComicReader extends StatefulWidget {
  const ComicReader({super.key, required this.item, this.page});
  final Item item;
  final int? page;
  @override
  State<ComicReader> createState() => _ComicReaderState();
}

class _Page {
  ui.Image? image;
  PageScan? scan;
  Size? size;
  bool broken = false;
}

class _ComicReaderState extends State<ComicReader> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  Item get item => widget.item;
  Library get lib => app.lib;
  late final look = ComicLook(item);
  late final List<Chapter> _parts = lib.store.chapters(item.id);
  ComicBook? _book;
  Object? _problem;
  final _pages = <int, _Page>{};
  final _loading = <int>{};
  final _paint = ValueNotifier(0);
  late final _sitting = Sitting(lib, item, Act.read, () => item.progress);
  Timer? _beat, _idle;

  int _p = 0;
  bool _chrome = false;

  /// It is some days since somebody read here.
  late bool _long = widget.page == null && WhereWereWe.after(item.movedAt, clock());
  int _turn = 0;
  Size _view = Size.zero;

  /// Zoom over the fitted size, and where the page's corner is on the screen.
  double _z = 1;
  Offset _at = Offset.zero;
  bool _placed = false;

  /// Sliding to the next page, or for a webtoon how far the page is scrolled.
  double _slide = 0;
  int _panel = -1;

  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  Offset _speed = Offset.zero;
  (double z, Offset at)? _goal;
  double? _slideGoal;
  int _slideDir = 0;

  int get count => _book?.pages.length ?? max(1, item.units);
  bool get webtoon => look.webtoon;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_key);
    lib.addListener(_changed);
    app.settings.addListener(_changed);
    _p = widget.page ?? item.place?['page'] as int? ?? 0;
    _open();
    _beat = Timer.periodic(const Duration(seconds: 10), (_) => _sitting.tick());
    _touch();
    immerse(true);
  }

  Future<void> _open() async {
    try {
      final b = await ComicBook.open(lib.path(item));
      if (!mounted) return unawaited(b.close());
      setState(() {
        _book = b;
        _p = _p.clamp(0, b.pages.length - 1);
      });
      _awake();
      _want();
    } on Object catch (e) {
      debugPrint('comic ${item.id}: $e');
      if (mounted) setState(() => _problem = e);
    }
  }

  void _awake() => stayAwake(look.awake);

  @override
  void dispose() {
    _beat?.cancel();
    _idle?.cancel();
    _single?.cancel();
    _ticker.dispose();
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_key);
    lib.removeListener(_changed);
    app.settings.removeListener(_changed);
    lib.whileClosing(() {
      _sitting.rest();
      _save();
    });
    for (final p in _pages.values) {
      p.image?.dispose();
    }
    unawaited(_book?.close());
    stayAwake(false);
    if (Platform.isAndroid) SystemChrome.setPreferredOrientations(const []);
    immerse(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _touch();
    } else if (state != AppLifecycleState.inactive) {
      _sitting.rest();
      _save();
    }
  }

  void _touch() {
    _sitting.go();
    _idle?.cancel();
    _idle = Timer(const Duration(minutes: 5), _sitting.rest);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _save({bool quiet = false}) {
    if (_book == null) return;
    final last = _spread(_p).reduce(max) >= count - 1;
    lib.moveTo(item, place: {'page': _p}, progress: last ? 1 : _p / max(1, count - 1), unit: _p, quiet: quiet);
  }

  // Pages

  void _want() {
    if (_book == null) return;
    final near = webtoon ? [0, 1, 2, -1, 3] : [0, 1, 2, -1, -2, 3];
    for (final d in near) {
      final p = _p + d;
      if (p >= 0 && p < count) unawaited(_load(p));
    }
    for (final k in _pages.keys.toList()) {
      if ((k - _p).abs() <= 5) continue;
      _pages[k]!
        ..image?.dispose()
        ..image = null;
    }
  }

  Future<void> _load(int p) async {
    final page = _pages[p] ??= _Page();
    if (page.image != null || page.broken || !_loading.add(p)) return;
    try {
      final buf = await ui.ImmutableBuffer.fromUint8List(await _book!.page(p));
      final info = await ui.ImageDescriptor.encoded(buf);
      final density = View.of(context).devicePixelRatio;
      final cap = min(info.width, max(1200, (_view.isEmpty ? 1000 : _view.width) * density * (webtoon ? 1.4 : 2.2)).round());
      final codec = await info.instantiateCodec(targetWidth: cap < info.width ? cap : null);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      info.dispose();
      buf.dispose();
      if (!mounted) return image.dispose();
      page
        ..image = image
        ..size = Size(image.width.toDouble(), image.height.toDouble())
        ..scan ??= await PageScan.of(image);
    } on Object catch (e) {
      debugPrint('comic page $p: $e');
      page.broken = true;
    } finally {
      _loading.remove(p);
    }
    if (mounted) setState(() {});
  }

  Rect _crop(int p) => look.crop ? _pages[p]?.scan?.crop ?? _whole : _whole;

  /// The size of a page in its own pixels, after cropping and turning.
  Size _own(int p) {
    final s = _pages[p]?.size, c = _crop(p);
    if (s == null) return const Size(1000, 1500);
    final w = s.width * c.width, h = s.height * c.height;
    return _turn.isOdd ? Size(h, w) : Size(w, h);
  }

  bool _wide(int p) {
    final s = _pages[p]?.size;
    return s != null && s.width > s.height * 1.05;
  }

  bool get _double => !webtoon && _turn == 0 && (look.layout == 'double' || look.layout == 'auto' && _view.width > _view.height * 1.05 && _view.width >= 700);

  /// The pages shown together with page [p]. The cover and wide pages stand alone.
  List<int> _spread(int p) {
    if (!_double || p == 0 || _wide(p)) return [p];
    var start = p;
    var run = 0;
    while (start > 1 && !_wide(start - 1)) {
      start--;
      run++;
    }
    final first = run.isEven ? p : p - 1;
    return first + 1 < count && !_wide(first + 1) ? [first, first + 1] : [first];
  }

  int? _next(int dir, [int? from]) {
    final now = _spread(from ?? _p), to = dir > 0 ? now.last + 1 : now.first - 1;
    if (to < 0 || to >= count) return null;
    return _spread(to).first;
  }

  // Where things are

  /// Page boxes for a spread, side by side, with the top left at zero.
  (List<(int, Rect)>, Size) _boxes(List<int> pages, [double zoom = 1]) {
    final own = [for (final p in pages) _own(p)];
    final tall = own.map((s) => s.height).reduce(max);
    final sizes = [for (final s in own) Size(s.width * tall / s.height, tall)];
    final wide = sizes.fold(0.0, (x, s) => x + s.width);
    final density = View.of(context).devicePixelRatio;
    final byWidth = _view.width / wide, byHeight = _view.height / tall;
    final k = zoom *
        switch (look.scale) {
          'height' => byHeight,
          'page' => min(byWidth, byHeight),
          'original' => 1 / density,
          _ => _view.width > _view.height * 1.05 && pages.length == 1 ? min(byWidth, byHeight * 1.9) : byWidth,
        };
    var x = 0.0;
    final order = look.rtl ? [for (var i = pages.length - 1; i >= 0; i--) i] : [for (var i = 0; i < pages.length; i++) i];
    final out = <(int, Rect)>[];
    for (final i in order) {
      out.add((pages[i], Rect.fromLTWH(x, 0, sizes[i].width * k, tall * k)));
      x += sizes[i].width * k;
    }
    return (out, Size(wide * k, tall * k));
  }

  Offset _home(Size s, {bool end = false}) => Offset(
        s.width <= _view.width ? (_view.width - s.width) / 2 : (look.rtl != end ? _view.width - s.width : 0),
        s.height <= _view.height ? (_view.height - s.height) / 2 : (end ? _view.height - s.height : 0),
      );

  Offset _hold(Offset at, Size s) => Offset(
        s.width <= _view.width ? (_view.width - s.width) / 2 : at.dx.clamp(_view.width - s.width, 0),
        s.height <= _view.height ? (_view.height - s.height) / 2 : at.dy.clamp(_view.height - s.height, 0),
      );

  void _settle({bool end = false}) {
    _z = 1;
    _goal = null;
    _speed = Offset.zero;
    _at = _home(_boxes(_spread(_p)).$2, end: end);
    _placed = true;
    _panel = -1;
    if (look.panels && !webtoon) _stepPanel(end ? -1 : 1, jump: true);
  }

  // Webtoon: one long strip, kept as a page and a distance into it.

  double _stripScale(int p) => min(_view.width, max(760.0, _view.height * .8)) / _own(p).width * _z;
  double _stripHeight(int p) => _own(p).height * _stripScale(p);

  void _scroll(double by) {
    var y = _slide + by;
    while (y < 0 && _p > 0) {
      _p--;
      y += _stripHeight(_p);
      _moved();
    }
    while (_p < count - 1 && y >= _stripHeight(_p)) {
      y -= _stripHeight(_p);
      _p++;
      _moved();
    }
    if (_p == 0) y = max(0, y);
    // The last screen of the strip stops at its end.
    var left = -y - _view.height;
    for (var p = _p; p < count && left < 0; p++) {
      left += _stripHeight(p);
    }
    if (left < 0) {
      y += left;
      _speed = Offset.zero;
      while (y < 0 && _p > 0) {
        _p--;
        y += _stripHeight(_p);
      }
      y = max(0, y);
    }
    _slide = y;
    _paint.value++;
  }

  void _moved() {
    _touch();
    _want();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() {});
      _save(quiet: true);
    });
  }

  // Moving

  void _go(int p, {bool end = false}) {
    setState(() {
      _long = false;
      _p = p.clamp(0, count - 1);
      _slide = 0;
      _slideGoal = null;
      _placed = false;
    });
    _want();
    _touch();
    _save(quiet: true);
    _placedEnd = end;
  }

  bool _placedEnd = false;

  void _run() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _tick(Duration t) {
    final dt = min(.04, (t - _last).inMicroseconds / 1e6);
    _last = t;
    var busy = false;
    if (_slideGoal case final to?) {
      final still = MediaQuery.disableAnimationsOf(context);
      _slide += (to - _slide) * (still ? 1 : 1 - exp(-dt / .055));
      if ((to - _slide).abs() < .8) {
        _slide = 0;
        _slideGoal = null;
        final n = _slideDir == 0 ? null : _next(_slideDir);
        final back = _slideDir < 0;
        _slideDir = 0;
        if (n != null) _go(n, end: back && look.panels);
      }
      busy = true;
    }
    if (_goal case (final z, final at)?) {
      final k = MediaQuery.disableAnimationsOf(context) ? 1.0 : 1 - exp(-dt / .075);
      _z += (z - _z) * k;
      _at += (at - _at) * k;
      if ((z - _z).abs() < .002 && (at - _at).distance < .5) {
        _z = z;
        _at = at;
        _goal = null;
      }
      busy = true;
    }
    if (_speed.distance > 14) {
      if (webtoon) {
        _scroll(-_speed.dy * dt);
      } else {
        final s = _boxes(_spread(_p), _z).$2, want = _at + _speed * dt;
        _at = _hold(want, s);
        if ((_at - want).distance > 1) _speed = Offset(_at.dx == want.dx ? _speed.dx : 0, _at.dy == want.dy ? _speed.dy : 0);
      }
      _speed *= exp(-dt * 3.4);
      busy = true;
    } else {
      _speed = Offset.zero;
    }
    _paint.value++;
    if (!busy) _ticker.stop();
  }

  /// Turns the page. [quick] skips the rest of a tall page.
  void _step(int dir, {bool quick = false}) {
    if (_book == null) return;
    _touch();
    if (_slideGoal != null) {
      final n = _next(_slideDir);
      _slide = 0;
      _slideGoal = null;
      if (n != null && _slideDir != 0) _go(n);
      _slideDir = 0;
      if (!_placed) _settle();
    }
    if (webtoon) {
      _strip(dir * _view.height * .82);
      return;
    }
    if (look.panels && !quick && _stepPanel(dir)) return;
    final s = _boxes(_spread(_p), _z).$2;
    // A page taller than the screen is read down before it turns.
    if (!quick && !look.panels && s.height > _view.height + 24) {
      final to = _hold(_at.translate(0, -dir * _view.height * .8), s);
      if ((to.dy - _at.dy).abs() > 24) {
        _goal = (_z, to);
        _run();
        return;
      }
    }
    if (_next(dir) == null) {
      if (dir > 0) _finished();
      return;
    }
    _slideDir = dir;
    _slideGoal = -dir * (look.rtl ? -1 : 1) * _view.width;
    _run();
  }

  double _stripLeft = 0;
  void _strip(double by) {
    if (MediaQuery.disableAnimationsOf(context)) return _scroll(by);
    _stripLeft = by;
    void more(Duration _) {
      if (!mounted || _stripLeft.abs() < 1) return;
      final d = _stripLeft * .2;
      _stripLeft -= d;
      _scroll(d);
      SchedulerBinding.instance.addPostFrameCallback(more);
      SchedulerBinding.instance.scheduleFrame();
    }

    more(Duration.zero);
  }

  bool _stepPanel(int dir, {bool jump = false}) {
    final pages = _spread(_p), all = <(int, Rect)>[];
    for (final p in pages) {
      final scan = _pages[p]?.scan;
      if (scan == null) return false;
      for (final r in scan.panels(rtl: look.rtl)) {
        all.add((p, r));
      }
    }
    if (all.length < 2) return false;
    final to = jump ? (dir > 0 ? 0 : all.length - 1) : _panel + dir;
    if (to < 0 || to >= all.length) return false;
    if (!jump) Haptic.tick();
    _panel = to;
    _focus(all[to].$1, all[to].$2);
    return true;
  }

  /// Zooms until part of a page fills the screen.
  void _focus(int page, Rect part) {
    final (boxes, _) = _boxes(_spread(_p));
    final box = boxes.firstWhere((b) => b.$1 == page).$2, c = _crop(page);
    final r = Rect.fromLTRB((part.left - c.left) / c.width, (part.top - c.top) / c.height, (part.right - c.left) / c.width, (part.bottom - c.top) / c.height);
    final on = Rect.fromLTWH(box.left + r.left * box.width, box.top + r.top * box.height, r.width * box.width, r.height * box.height).inflate(6);
    final z = min(_view.width / on.width, _view.height / on.height).clamp(.4, 6.0);
    _goal = (z, Offset(_view.width / 2 - on.center.dx * z, _view.height / 2 - on.center.dy * z));
    _run();
  }

  Item? get _following {
    if ((item.series ?? '').isEmpty || item.seriesNo == null) return null;
    final rest = lib.everything.where((i) => i.kind == Kind.comic && i.series == item.series && (i.seriesNo ?? -1) > item.seriesNo!).toList()..sort((a, b) => a.seriesNo!.compareTo(b.seriesNo!));
    return rest.firstOrNull;
  }

  void _finished() {
    _save();
    final next = _following;
    showNote(t('reader.finished', {'title': item.title}), action: next == null ? t('common.close') : t('comic.nextOne'), onAction: () {
      Navigator.maybePop(context);
      if (next != null) openBook(app.rootContext, next);
    });
  }

  // Touch

  double _z0 = 1;
  Offset _grab = Offset.zero;
  bool _pinch = false, _sliding = false;
  DateTime _tapped = DateTime(0);
  Offset _tapAt = Offset.zero;
  Timer? _single;

  void _start(ScaleStartDetails d) {
    _speed = Offset.zero;
    _stripLeft = 0;
    _goal = null;
    _z0 = _z;
    _grab = d.localFocalPoint;
    _pinch = d.pointerCount > 1;
    _sliding = false;
  }

  void _update(ScaleUpdateDetails d) {
    if (d.pointerCount > 1) _pinch = true;
    if (webtoon) {
      if (_pinch) {
        final z = (_z0 * d.scale).clamp(.5, 3.0), k = z / _z;
        _z = z;
        _slide *= k;
        _scroll(d.localFocalPoint.dy * (k - 1));
      }
      _scroll(-d.focalPointDelta.dy);
      return;
    }
    if (_slideGoal != null) return;
    final size = _boxes(_spread(_p), _z).$2;
    if (_pinch) {
      final z = (_z0 * d.scale).clamp(.6, 6.0);
      _at = d.localFocalPoint - (d.localFocalPoint - _at) * (z / _z) + d.focalPointDelta;
      _z = z;
    } else {
      final moved = d.localFocalPoint - _grab;
      final roomX = size.width > _view.width + 1;
      final edge = !roomX || (_at.dx >= -.5 && d.focalPointDelta.dx > 0) || (_at.dx <= _view.width - size.width + .5 && d.focalPointDelta.dx < 0);
      if (!_sliding && edge && moved.dx.abs() > 10 && moved.dx.abs() > moved.dy.abs() * 1.3) _sliding = true;
      if (_sliding) {
        var x = _slide + d.focalPointDelta.dx;
        final dir = (x < 0) != look.rtl ? 1 : -1;
        if (_next(dir) == null) x = (x * .4).clamp(-40, 40);
        _slide = x;
      } else {
        _at = _hold(_at + d.focalPointDelta, size);
      }
    }
    _paint.value++;
  }

  void _end(ScaleEndDetails d) {
    final v = d.velocity.pixelsPerSecond;
    if (webtoon) {
      if (!_pinch) _speed = v;
      return _run();
    }
    if (_sliding) {
      final x = _slide, dir = (x < 0) != look.rtl ? 1 : -1;
      final far = x.abs() > _view.width * .28 || (v.dx.abs() > 350 && v.dx.sign == x.sign);
      if (far && _next(dir) != null) {
        _slideDir = dir;
        _slideGoal = x.sign * _view.width;
      } else {
        if (far && dir > 0) _finished();
        _slideDir = 0;
        _slideGoal = 0;
      }
      return _run();
    }
    if (_pinch) {
      if (_z < 1 && _panel < 0) {
        _goal = (1, _home(_boxes(_spread(_p)).$2));
      } else {
        _goal = (_z, _hold(_at, _boxes(_spread(_p), _z).$2));
      }
      return _run();
    }
    _speed = v;
    _run();
  }

  void _tap(TapUpDetails d) {
    final now = DateTime.now(), at = d.localPosition;
    _single?.cancel();
    if (now.difference(_tapped).inMilliseconds < 300 && (at - _tapAt).distance < 40) {
      _tapped = DateTime(0);
      return _double$(at);
    }
    _tapped = now;
    _tapAt = at;
    final x = at.dx / max(1, _view.width);
    final side = look.zones == 'off' || _chrome
        ? 0
        : look.zones == 'forward'
            ? (x < .3 && at.dy < _view.height * .35 ? -1 : (x < .3 || x > .7 ? 1 : 0))
            : (x < .3 ? -1 : (x > .7 ? 1 : 0)) * (look.rtl ? -1 : 1);
    if (side != 0) return _step(side);
    _single = Timer(const Duration(milliseconds: 230), () => setState(() => _chrome = !_chrome));
  }

  void _double$(Offset at) {
    if (webtoon) {
      final z = _z > 1.05 ? 1.0 : 1.8, k = z / _z;
      _z = z;
      _slide *= k;
      _scroll(at.dy * (k - 1));
      setState(() {});
      return;
    }
    if (_z > 1.05) {
      _panel = -1;
      _goal = (1, _home(_boxes(_spread(_p)).$2));
      return _run();
    }
    final (boxes, _) = _boxes(_spread(_p), _z);
    for (final (p, box) in boxes) {
      final r = box.shift(_at);
      if (!r.contains(at)) continue;
      final c = _crop(p);
      final spot = Offset(c.left + (at.dx - r.left) / r.width * c.width, c.top + (at.dy - r.top) / r.height * c.height);
      final panels = _turn == 0 ? _pages[p]?.scan?.panels(rtl: look.rtl) ?? const <Rect>[] : const <Rect>[];
      final hit = panels.length < 2 ? null : panels.where((x) => x.contains(spot)).firstOrNull;
      if (hit != null) {
        _panel = panels.indexOf(hit);
        return _focus(p, hit);
      }
    }
    const z = 2.2;
    _goal = (z, _hold(at - (at - _at) * (z / _z), _boxes(_spread(_p), z).$2));
    _run();
  }

  void _wheel(PointerScrollEvent e) {
    if (HardwareKeyboard.instance.isControlPressed) return _zoomBy(e.scrollDelta.dy < 0 ? 1.15 : 1 / 1.15, e.localPosition);
    if (webtoon) return _strip(_stripLeft + e.scrollDelta.dy * 1.6);
    final s = _boxes(_spread(_p), _z).$2, now = _goal?.$2 ?? _at;
    final to = _hold(now - e.scrollDelta, s);
    if ((to - now).distance > 2) {
      _goal = (_z, to);
      return _run();
    }
    final t = DateTime.now();
    if (e.scrollDelta.dy.abs() < 4 || t.difference(_wheeled).inMilliseconds < 260) return;
    _wheeled = t;
    _step(e.scrollDelta.dy > 0 ? 1 : -1, quick: true);
  }

  DateTime _wheeled = DateTime(0);

  void _zoomBy(double k, [Offset? at]) {
    final focus = at ?? _view.center(Offset.zero);
    if (webtoon) {
      final z = (_z * k).clamp(.5, 3.0), r = z / _z;
      _z = z;
      _slide *= r;
      _scroll(focus.dy * (r - 1));
      return;
    }
    final (z0, at0) = _goal ?? (_z, _at);
    final z = (z0 * k).clamp(.5, 6.0);
    _goal = (z, _hold(focus - (focus - at0) * (z / z0), _boxes(_spread(_p), z).$2));
    _run();
  }

  bool _key(KeyEvent e) {
    if (e is KeyUpEvent || !mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final k = e.logicalKey, side = look.rtl ? -1 : 1;
    if (app.settings.volumeKeys && Platform.isAndroid && (k == LogicalKeyboardKey.audioVolumeDown || k == LogicalKeyboardKey.audioVolumeUp)) {
      _step(k == LogicalKeyboardKey.audioVolumeDown ? 1 : -1);
    } else if (k == LogicalKeyboardKey.arrowRight) {
      _step(side, quick: !look.panels);
    } else if (k == LogicalKeyboardKey.arrowLeft) {
      _step(-side, quick: !look.panels);
    } else if (k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.pageDown || k == LogicalKeyboardKey.arrowDown) {
      _step(HardwareKeyboard.instance.isShiftPressed ? -1 : 1);
    } else if (k == LogicalKeyboardKey.pageUp || k == LogicalKeyboardKey.arrowUp) {
      _step(-1);
    } else if (k == LogicalKeyboardKey.home) {
      _go(0);
    } else if (k == LogicalKeyboardKey.end) {
      _go(_spread(count - 1).first);
    } else if (k == LogicalKeyboardKey.equal || k == LogicalKeyboardKey.numpadAdd || k == LogicalKeyboardKey.add) {
      _zoomBy(1.25);
    } else if (k == LogicalKeyboardKey.minus || k == LogicalKeyboardKey.numpadSubtract) {
      _zoomBy(.8);
    } else if (k == LogicalKeyboardKey.digit0) {
      setState(_settle);
    } else if (k == LogicalKeyboardKey.keyB) {
      _bookmark();
    } else if (k == LogicalKeyboardKey.keyT) {
      _grid();
    } else if (k == LogicalKeyboardKey.keyG) {
      _ask();
    } else if (e.character == '?') {
      openKeys(context, [
        ([t('keys.space')], t('reader.nextPage')),
        ([t('keys.shift'), t('keys.space')], t('reader.previousPage')),
        (['←', '→'], t('keys.turn')),
        (['G'], t('reader.goToPage')),
        (['T'], t('comic.pagesTip')),
        (['B'], t('reader.markPage')),
        (['+', '-'], t('keys.zoom')),
        (['0'], t('keys.wholePage')),
        ([t('keys.home'), t('keys.end')], t('about.keys.endsDoes')),
        if (canFullScreen) (['F11'], t('reader.fullScreen')),
        ([t('about.keys.esc')], t('common.close')),
      ]);
    } else if (k == LogicalKeyboardKey.f11) {
      toggleFullScreen();
    } else if (k == LogicalKeyboardKey.escape) {
      _chrome ? setState(() => _chrome = false) : Navigator.maybePop(context);
    } else {
      return false;
    }
    return true;
  }

  // Tools

  Saved? get _mark => lib.savedIn(item).where((s) => s.kind == MarkKind.bookmark && _spread(_p).contains(s.place['page'])).firstOrNull;

  void _bookmark() {
    if (_mark case final old?) return lib.dropSaved(old);
    lib.putSaved(Saved(id: newId(), item: item.id, kind: MarkKind.bookmark, place: {'page': _p}, at: _p / max(1, count - 1), text: t('common.page', {'n': _p + 1}), createdAt: clock()));
  }

  void _set(String key, Object? v) {
    look.set(key, v);
    _relook();
  }

  void _relook() {
    _awake();
    setState(() {
      _slide = 0;
      _z = 1;
      _p = _spread(_p).first;
      _placed = false;
    });
    _want();
  }

  void _rotate() {
    if (!Platform.isAndroid) {
      setState(() => _turn = (_turn + 1) % 4);
      _relook();
      return;
    }
    openSheet<void>(context, (context) {
      Widget row(String title, IconPaths icon, VoidCallback go) => A4Row(title, icon: icon, onTap: () {
            Navigator.pop(context);
            go();
          });
      return ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
        SheetTitle(t('comic.rotation')),
        row(t('comic.rotateFollow'), A4Icons.smartphone, () => SystemChrome.setPreferredOrientations(const [])),
        row(t('comic.rotateUpright'), A4Icons.arrowUpDown, () => SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp])),
        row(t('comic.rotateSideways'), A4Icons.arrowLeftRight, () => SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight])),
        row(t('comic.rotateQuarter'), A4Icons.rotateCw, () {
          setState(() => _turn = (_turn + 1) % 4);
          _relook();
        }),
      ]);
    });
  }

  Future<void> _ask() async {
    final to = await askPage(context, now: _p + 1, count: count);
    if (to != null && mounted) _go(webtoon ? to - 1 : _spread(to - 1).first);
  }

  Future<void> _grid() async {
    final to = await openSheet<int>(context, (_) => _Pages(item, _book!, _p, _parts), tall: true);
    if (to != null) _go(_spread(to).first);
  }

  Future<void> _savePage() async {
    final name = _book!.pages[_p].split('/').last, end = name.split('.').last.toLowerCase();
    final ok = await Files.saveBytes('${item.title} ${_p + 1}.$end', end == 'png' ? 'image/png' : end == 'webp' ? 'image/webp' : 'image/jpeg', await _book!.page(_p));
    if (ok) showNote(t('comic.pageSaved'));
  }

  int get _part {
    var n = 0;
    for (final (i, c) in _parts.indexed) {
      if (c.a <= _p) n = i;
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    if (_problem != null) {
      return A4Page(bar: TopBar(item.title), children: [const SizedBox(height: 120), Empty(A4Icons.image, t('comic.wontOpenTitle'), switch (_problem) { final FormatException e => e.message, _ => t('comic.wontOpen') }, action: A4Button(t('reader.toLibrary'), () => Navigator.maybePop(context)))]);
    }
    final back = switch (app.settings.raw('comicBack')) { 'black' => const Color(0xFF000000), 'white' => const Color(0xFFFFFFFF), _ => Dye.ink };
    final here = _spread(_p), part = _parts.isEmpty ? '' : ' · ${chapterName(_parts[_part].title, _part)}';
    final many = _parts.length > 1;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ColoredBox(
        color: back,
        child: Stack(children: [
          Positioned.fill(
            child: LayoutBuilder(builder: (context, box) {
              if (_view != box.biggest) {
                _view = box.biggest;
                _placed = false;
              }
              if (!webtoon && !_placed && here.every((p) => _pages[p]?.size != null || (_pages[p]?.broken ?? false))) {
                _settle(end: _placedEnd);
                _placedEnd = false;
              }
              return Listener(
                onPointerSignal: (e) {
                  if (e is PointerScrollEvent) _wheel(e);
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _tap,
                  onScaleStart: _start,
                  onScaleUpdate: _update,
                  onScaleEnd: _end,
                  onLongPress: () => openSheet<void>(
                    context,
                    (context) => ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                      SheetTitle(t('common.page', {'n': _p + 1})),
                      A4Row(_mark == null ? t('reader.markPage') : t('reader.unmarkPage'), icon: A4Icons.bookmark, onTap: () {
                        Navigator.pop(context);
                        _bookmark();
                      }),
                      A4Row(t('comic.savePage'), icon: A4Icons.download, onTap: () {
                        Navigator.pop(context);
                        _savePage();
                      }),
                    ]),
                  ),
                  child: Semantics(
                    image: true,
                    label: t('common.pageOf', {'n': _p + 1, 'count': count}),
                    child: CustomPaint(size: box.biggest, painter: _ComicPainter(this)),
                  ),
                ),
              );
            }),
          ),
          if (here.any((p) => _pages[p]?.image == null && !(_pages[p]?.broken ?? false)))
            Positioned.fill(child: IgnorePointer(child: _PagesSoon(here.length, t(_book == null ? 'reader.opening' : 'comic.pageComing')))),
          if (_mark != null && !_chrome) Positioned(right: 20, top: MediaQuery.paddingOf(context).top, child: IgnorePointer(child: IconBtn(A4Icons.bookmark, '', null, filled: true, color: c.accent))),
          ReaderChrome(
            show: _chrome,
            title: item.title,
            sub: '${here.length > 1 ? t('comic.pagesOf', {'a': here.first + 1, 'b': here.last + 1, 'count': count}) : t('common.pageOf', {'n': _p + 1, 'count': count})}${many ? part : ''}',
            marked: _mark != null,
            onMark: _bookmark,
            actions: [IconBtn(A4Icons.layoutGrid, t('comic.pagesTip'), _grid)],
            value: _p,
            count: count,
            rtl: look.rtl,
            onSlide: (v) {
              if (v == _p) return;
              _go(webtoon ? v : _spread(v).first);
            },
            onSlideEnd: (v) => _go(webtoon ? v : _spread(v).first),
            before: many ? null : t('comic.firstPage'),
            after: many ? null : t('comic.lastPage'),
            onAsk: count > 1 ? _ask : null,
            onPrevious: many ? () => _go(_parts[_parts[_part].a == _p ? max(0, _part - 1) : _part].a) : () => _go(0),
            onNext: many ? (_part + 1 < _parts.length ? () => _go(_parts[_part + 1].a) : null) : () => _go(_spread(count - 1).first),
            tools: [
              Tool(A4Icons.smartphone, t('comic.mode'), () => _openLook(0), tip: t('comic.readingMode')),
              Tool(A4Icons.crop, look.crop ? t('comic.uncrop') : t('comic.crop'), () {
                _set('crop', !look.crop);
                showNote(look.crop ? t('comic.cropped') : t('comic.uncropped'));
              }, color: look.crop ? c.accent : null),
              Tool(A4Icons.rotate3d, t('comic.rotation'), _rotate),
              Tool(A4Icons.settings, t('comic.settings'), () => _openLook(1)),
            ],
          ),
          if (_long && !_chrome && _book != null && _p > 0)
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 12,
              child: Center(child: WhereWereWe(onBack: () => _go(webtoon ? _p - 1 : _next(-1) ?? 0), onDone: () => setState(() => _long = false))),
            ),
        ]),
      ),
    );
  }

  void _openLook(int tab) => openSheet<void>(context, (_) => _LookSheet(look, tab, _set, _relook), tall: true);
}

class _ComicPainter extends CustomPainter {
  _ComicPainter(this.s) : super(repaint: s._paint);
  final _ComicReaderState s;

  void _page(Canvas canvas, int p, Rect to, Paint paint) {
    final page = s._pages[p], image = page?.image;
    if (image == null) {
      if (!(page?.broken ?? false)) return;
      final words = TextPainter(
          text: TextSpan(text: t('comic.pageDamaged', {'n': p + 1}), style: T.titleM.copyWith(color: const Color(0xFF8A8699))), textDirection: TextDirection.ltr)
        ..layout(maxWidth: to.width);
      words.paint(canvas, to.center - Offset(words.width / 2, words.height / 2));
      return;
    }
    final c = s._crop(p);
    final from = Rect.fromLTRB(c.left * image.width, c.top * image.height, c.right * image.width, c.bottom * image.height);
    if (s._turn == 0) return canvas.drawImageRect(image, from, to, paint);
    canvas
      ..save()
      ..translate(to.center.dx, to.center.dy)
      ..rotate(s._turn * pi / 2);
    final size = s._turn.isOdd ? Size(to.height, to.width) : to.size;
    canvas
      ..drawImageRect(image, from, Rect.fromCenter(center: Offset.zero, width: size.width, height: size.height), paint)
      ..restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (s._book == null) return;
    canvas.clipRect(Offset.zero & size);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..colorFilter = s.look.filter;
    if (s.webtoon) {
      var y = -s._slide;
      for (var p = s._p; p < s.count && y < size.height; p++) {
        final h = s._stripHeight(p), w = s._own(p).width * s._stripScale(p);
        _page(canvas, p, Rect.fromLTWH((size.width - w) / 2, y, w, h + .5), paint);
        y += h;
      }
      return;
    }
    final here = s._spread(s._p);
    for (final (p, box) in s._boxes(here, s._z).$1) {
      _page(canvas, p, box.shift(s._at + Offset(s._slide, 0)), paint);
    }
    if (s._slide == 0) return;
    final dir = (s._slide < 0) != s.look.rtl ? 1 : -1, n = s._next(dir);
    if (n == null) return;
    final (boxes, whole) = s._boxes(s._spread(n));
    final home = s._home(whole) + Offset(s._slide + (s._slide < 0 ? size.width : -size.width), 0);
    for (final (p, box) in boxes) {
      _page(canvas, p, box.shift(home), paint);
    }
  }

  @override
  bool shouldRepaint(_ComicPainter old) => true;
}

class _LookSheet extends StatefulWidget {
  const _LookSheet(this.look, this.tab, this.set, this.reload);
  final ComicLook look;
  final int tab;
  final void Function(String key, Object? value) set;
  final VoidCallback reload;
  @override
  State<_LookSheet> createState() => _LookSheetState();
}

class _LookSheetState extends State<_LookSheet> {
  late int _tab = widget.tab;
  ComicLook get l => widget.look;
  void _set(String k, Object? v) {
    widget.set(k, v);
    setState(() {});
  }

  Future<void> _pick(String key, String title, Map<String, String> options, String now) async {
    final v = await pickOne(context, title, options, now);
    if (v != null) _set(key, v);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, s = app.settings;
    Widget label(String s) => Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 8), child: Text(s, style: T.labelS.copyWith(color: c.text3)));
    Widget slider(String name, IconPaths icon, double v, double min, double max, String key, double neutral, [Place place = Place.slide]) => Column(children: [
          A4Row(name, icon: icon, value: v == neutral ? t('comic.normal') : '${(v * 100).round()}%'),
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 0, 12, 4),
            child: A4Slider(value: v, min: min, max: max, steps: ((max - min) * 20).round(), label: name, place: place, say: (x) => '${(x * 100).round()}%', onChanged: (x) => _set(key, (x - neutral).abs() < .02 ? null : x)),
          ),
        ]);
    final body = switch (_tab) {
      0 => [
          label(t('comic.thisComicMode')),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text(t('comic.direction'), style: T.titleS.copyWith(color: c.text))),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Seg(comicModes, l.mode, (v) => _set('mode', v))),
          A4Row(t('comic.layout'), icon: A4Icons.columns2, value: comicLayouts[l.layout], dim: l.webtoon, onTap: () => _pick('layout', t('comic.layout'), comicLayouts, l.layout)),
          A4Row(t('comic.scale'), icon: A4Icons.moveVertical, value: comicScales[l.scale], dim: l.webtoon, onTap: () => _pick('scale', t('comic.scale'), comicScales, l.scale)),
          A4Row(t('comic.tapZones'), icon: A4Icons.arrowLeftRight, value: _zones[l.zones], onTap: () => _pick('zones', t('comic.tapZones'), _zones, l.zones)),
          A4Row(t('comic.cropBorders'), icon: A4Icons.crop, sub: t('comic.cropBordersSub'), on: l.crop, onTap: () => _set('crop', !l.crop)),
          A4Row(t('comic.awake'), icon: A4Icons.sun, sub: t('comic.awakeThis'), on: l.awake, onTap: () => _set('awake', !l.awake)),
          A4Row(t('comic.panels'), icon: A4Icons.scan, sub: t('comic.panelsSub'), on: l.panels, dim: l.webtoon, onTap: () => _set('panels', !l.panels)),
          if (l.changed)
            A4Row(t('comic.useDefaults'), icon: A4Icons.rotateCcw, onTap: () {
              l.clear();
              widget.reload();
              setState(() {});
            }),
        ],
      1 => [
          label(t('comic.everyComic')),
          A4Row(t('comic.direction'), icon: A4Icons.arrowLeftRight, value: comicModes[s.comicMode], onTap: () async {
            final v = await pickOne(context, t('comic.direction'), comicModes, s.comicMode, sub: t('comic.directionSub'));
            if (v != null) s.set('comicMode', v);
            _again();
          }),
          A4Row(t('comic.layout'), icon: A4Icons.columns2, value: comicLayouts[s.comicLayout], onTap: () async {
            final v = await pickOne(context, t('comic.layout'), comicLayouts, s.comicLayout);
            if (v != null) s.set('comicLayout', v);
            _again();
          }),
          A4Row(t('comic.scale'), icon: A4Icons.moveVertical, value: comicScales[s.comicScale], onTap: () async {
            final v = await pickOne(context, t('comic.scale'), comicScales, s.comicScale);
            if (v != null) s.set('comicScale', v);
            _again();
          }),
          A4Row(t('comic.aroundPage'), icon: A4Icons.palette, value: _backs[s.raw('comicBack') ?? 'ink'], onTap: () async {
            final v = await pickOne(context, t('comic.aroundPage'), _backs, s.raw('comicBack') as String? ?? 'ink');
            if (v != null) s.set('comicBack', v);
            _again();
          }),
          A4Row(t('comic.cropBorders'), icon: A4Icons.crop, sub: t('comic.cropBordersSub'), on: s.comicCrop, onTap: () {
            s.set('comicCrop', !s.comicCrop);
            _again();
          }),
          A4Row(t('comic.awake'), icon: A4Icons.sun, sub: t('comic.awakeEvery'), on: s.comicAwake, onTap: () {
            s.set('comicAwake', !s.comicAwake);
            _again();
          }),
          if (Platform.isAndroid)
            A4Row(t('comic.volumeKeys'), icon: A4Icons.volume2, on: s.volumeKeys, onTap: () {
              s.set('volumeKeys', !s.volumeKeys);
              setState(() {});
            }),
        ],
      _ => [
          label(t('comic.thisComic')),
          slider(t('comic.brightness'), A4Icons.sun, l.light, .3, 1, 'light', 1, Place.warmth),
          slider(t('comic.contrast'), A4Icons.contrast, l.contrast, .6, 1.6, 'contrast', 1),
          slider(t('comic.warmth'), A4Icons.moon, l.warmth, 0, 1, 'warmth', 0, Place.warmth),
          A4Row(t('comic.grey'), icon: A4Icons.circle, on: l.grey, onTap: () => _set('grey', l.grey ? null : true)),
          A4Row(t('comic.invert'), icon: A4Icons.arrowUpDown, sub: t('comic.invertSub'), on: l.invert, onTap: () => _set('invert', l.invert ? null : true)),
        ],
    };
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        for (final (i, name) in [t('comic.readingMode'), t('comic.general'), t('comic.filters')].indexed)
          Expanded(
            child: Tap(
              radius: 8,
              selected: _tab == i,
              onTap: () => setState(() => _tab = i),
              child: Column(children: [
                const SizedBox(height: 6),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: FittedBox(fit: BoxFit.scaleDown, child: Text(name, style: T.titleS.copyWith(color: _tab == i ? c.accent : c.text2)))),
                const SizedBox(height: 11),
                Container(height: 3, width: 105, decoration: BoxDecoration(color: _tab == i ? c.accent : null, borderRadius: const BorderRadius.vertical(top: Radius.circular(3)))),
              ]),
            ),
          ),
      ]),
      Container(height: 1, color: c.line),
      Flexible(child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: body)),
    ]);
  }

  void _again() {
    if (!mounted) return;
    widget.reload();
    setState(() {});
  }
}

/// Frames of a comic page, where the real ones will be.
class _PagesSoon extends StatelessWidget {
  const _PagesSoon(this.pages, this.label);
  final int pages;
  final String label;
  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Frames(pages))),
        Positioned.fill(child: Center(child: Moment(label, size: 72))),
      ]);
}

class _Frames extends CustomPainter {
  const _Frames(this.pages);
  final int pages;

  @override
  void paint(Canvas c, Size s) {
    final w = min(s.width / pages, s.height / 1.5), h = w * 1.5, paint = Paint()..color = const Color(0x1AFFFFFF);
    for (var p = 0; p < pages; p++) {
      final at = Offset((s.width - w * pages) / 2 + w * p, (s.height - h) / 2);
      for (final (x, y, a, b) in const [(.05, .04, .95, .33), (.05, .36, .55, .64), (.58, .36, .95, .64), (.05, .67, .42, .96), (.45, .67, .95, .96)]) {
        c.drawRRect(RRect.fromLTRBR(at.dx + x * w, at.dy + y * h, at.dx + a * w, at.dy + b * h, const Radius.circular(4)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Frames old) => old.pages != pages;
}

/// Every page as a small picture, with the bookmarks beside it.
class _Pages extends StatefulWidget {
  const _Pages(this.item, this.book, this.now, this.parts);
  final Item item;
  final ComicBook book;
  final int now;
  final List<Chapter> parts;
  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  String _tab = 'pages';

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Seg({'pages': t('reader.pages'), if (widget.parts.length > 1) 'parts': t('comic.issues'), 'marks': t('marks.bookmarks')}, _tab, (v) => setState(() => _tab = v)),
      ),
      Expanded(
        child: switch (_tab) {
          'marks' => MarksSheet(widget.item, bare: true, only: MarkKind.bookmark, onGo: (s) => Navigator.pop(context, s.place['page'] as int)),
          'parts' => ListView(padding: EdgeInsets.zero, children: [
              for (final (i, x) in widget.parts.indexed) A4Row(chapterName(x.title, i), value: t('common.page', {'n': x.a + 1}), onTap: () => Navigator.pop(context, x.a)),
            ]),
          _ => LayoutBuilder(builder: (context, box) {
              final n = max(3, box.maxWidth ~/ 116), w = (box.maxWidth - 40 - (n - 1) * 10) / n, h = w * 1.5 + 22;
              return GridView.builder(
                controller: ScrollController(initialScrollOffset: max(0, (widget.now ~/ n) * (h + 10) - box.maxHeight * .3)),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: n, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: h),
                itemCount: widget.book.pages.length,
                itemBuilder: (context, i) => Tap(
                  radius: 8,
                  label: t('common.page', {'n': i + 1}),
                  onTap: () => Navigator.pop(context, i),
                  child: Column(children: [
                    Expanded(
                      child: DecoratedBox(
                        position: DecorationPosition.foreground,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: i == widget.now ? Border.all(color: c.accent, width: 2) : null),
                        child: ClipRRect(borderRadius: BorderRadius.circular(6), child: Container(color: c.surface2, width: double.infinity, child: _Thumb(widget.book, i, w))),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text('${i + 1}', style: T.labelM.copyWith(color: i == widget.now ? c.accent : c.text2)),
                  ]),
                ),
              );
            }),
        },
      ),
    ]);
  }
}

class _Thumb extends StatefulWidget {
  const _Thumb(this.book, this.page, this.width);
  final ComicBook book;
  final int page;
  final double width;
  @override
  State<_Thumb> createState() => _ThumbState();
}

class _ThumbState extends State<_Thumb> {
  late final Future<Uint8List> _bytes = widget.book.page(widget.page);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _bytes,
        builder: (context, s) => s.data == null
            ? const SizedBox()
            : Image.memory(s.data!, fit: BoxFit.cover, cacheWidth: (widget.width * MediaQuery.devicePixelRatioOf(context)).round(), errorBuilder: (_, _, _) => const SizedBox(), gaplessPlayback: true),
      );
}
