import 'dart:math';

import '../../data/lang.dart';
import '../kit.dart';
import 'paint.dart';

final soapPullRefresh = Control(
  Style.soap,
  'pull-refresh',
  skins: [Skin<PullData>(SoapPullRefresh.new)],
  film: Film(
    (toy) => PullData(toy.value, label: t('motion.film.pull')),
    show: (context, toy) => _Page(toy),
    acts: drag(.05, .5, (.5, .5), (.5, 1.05)),
    pose: (toy) => toy.value = .7,
    shots: const [0, .2, .35, .5, .6, .75, 1, 1.3, 1.62, 1.72, 1.77, 1.82, 1.95, 2.3],
    size: const Size(330, 360),
    width: 256,
  ),
);

/// A sheet of film spans the gap between the bar and a page that is pulled down. While the page is looked for anew it
/// swells and its colours swirl; then it tears from one side to the other. Let go too early, it is pressed flat again.
class SoapPullRefresh extends StatefulWidget {
  const SoapPullRefresh(this.data, {super.key});
  final PullData data;
  @override
  State<SoapPullRefresh> createState() => _SoapPullRefreshState();
}

class _SoapPullRefreshState extends State<SoapPullRefresh> with FxControl, Soapy {
  static const _tears = .22;
  late final _sheet = Bub(Offset.zero, Size.zero, glow: d.busy ? 1 : .5, corner: 12);
  final _wind = Spring(0, 14, 6), _swell = Spring(0, 90, 7);
  late bool _torn = d.done;
  double _tear = -1;
  Offset _from = Offset.zero;

  PullData get d => widget.data;
  @override
  FxRole get role => FxRole.read;
  double get _gap => max(0, d.pull * d.room);

  @override
  void initState() {
    super.initState();
    if (d.busy) WidgetsBinding.instance.addPostFrameCallback((_) => stir());
  }

  @override
  void didUpdateWidget(SoapPullRefresh old) {
    super.didUpdateWidget(old);
    final was = old.data, by = d.pull - was.pull;
    if (d.pull >= 1 && was.pull < 1 && !d.busy) {
      Haptic.tick();
      _sheet.hit(3);
    }
    if (by.abs() > .001 && lively) {
      _sheet.hit((-by * 12).clamp(-1.2, 1.2));
      flow += by.abs() * 1.4;
      _wind.v += by * 3;
    }
    _sheet.glow.to = d.busy || d.pull >= 1 ? 1 : .5;
    if (d.busy && !was.busy) {
      Haptic.beat();
      _swell.v += 26;
      strike();
    }
    if (d.done && !was.done || was.busy && !d.busy) _burst(was.pull * was.room);
    if (_torn && !d.done && (d.busy || by > 0 && !was.done) || d.pull <= .02) _torn = false;
    if (by != 0 || d.busy != was.busy || d.done != was.done) stir();
  }

  void _burst(double gap) {
    final s = box;
    _torn = true;
    if (s == null || gap < 8 || strike() == 0) return;
    Haptic.beat();
    final area = _area(s, gap), side = rnd(1) < .5 ? .3 : .7;
    _from = Offset(area.left + area.width * side + rnd(-12, 12), area.center.dy - area.height * rnd(.05, .2));
    _tear = 0;
    shout(area.center);
    Soap.pop(front, ink, area, corner: 12, from: _from, mist: 90, beads: 8, lasts: _tears * .9, force: .8);
  }

  Rect _area(Size s, double gap) => Rect.fromLTRB(4, 2.5, s.width - 4, max(3, gap - 2.5));

  @override
  bool move(double dt) {
    if (_tear >= 0) {
      _tear += dt;
      if (_tear > _tears || !lively) _tear = -1;
    }
    if (d.busy && lively) {
      flow += dt * 1.9;
      _wind.to = sin(flow * .9) * 2.6;
      _swell.to = 1.5 + 1.3 * sin(flow * 1.7);
    } else {
      _wind.to = _swell.to = 0;
    }
    _wind.step(dt);
    _swell.step(dt);
    return (d.busy && lively) | flows(dt) | _sheet.step(dt) | !_wind.rests | !_swell.rests | (_tear >= 0);
  }

  void _paint(Canvas c, Size size) {
    behind(c);
    final gap = _gap;
    if (gap < 3 && _tear < 0 || _torn && _tear < 0) return;
    final area = _area(size, gap), by = min(_swell.x, 2.4);
    _sheet
      ..put(area.center, Size(area.width / 2, area.height / 2 + by * clamp01(gap / 40)))
      ..corner = min(12, area.height / 2);
    Soap.paint(
      c,
      Foam([_sheet], solid: .5, grain: 58, center: Offset(size.width * .42, area.center.dy), swirl: _wind.x, swirlReach: size.width * .3, shadow: .5, tear: _tear < 0 ? 0 : 3 + _tear / _tears * size.width * .8, tearAt: _from),
      ink, flow, moving: d.busy || _tear >= 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, gap = _gap;
    return Semantics(
      liveRegion: d.busy || d.done,
      label: gap > 0 || d.busy ? d.label : null,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: SizedBox(
            height: d.room,
            child: filmed(
              _paint,
              child: d.label == null || gap < 30 || _torn
                  ? const SizedBox(width: double.infinity)
                  : Stack(children: [
                      Positioned(
                        left: 24,
                        right: 24,
                        top: 6,
                        height: gap - 12,
                        child: Center(
                          child: Transform.scale(
                            scale: back(clamp01((gap - 30) / 16)).clamp(0, 1.2),
                            child: Text(d.label!, maxLines: gap > 60 ? 2 : 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.6), style: T.labelL.copyWith(color: c.text, fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small page to pull on, for the film and the gallery.
class _Page extends StatefulWidget {
  const _Page(this.toy);
  final Toy toy;
  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with FxControl {
  final _pull = Spring(0, 380, 26);
  bool _held = false, _busy = false, _done = false;
  @override
  FxRole get role => widget.toy.role;

  @override
  void initState() {
    super.initState();
    _pull.x = _pull.to = widget.toy.value;
  }

  @override
  bool move(double dt) {
    if (!_held) _pull.step(dt);
    setState(() {});
    return !_held && !_pull.rests;
  }

  void _drag(DragUpdateDetails e) {
    _held = true;
    _pull.x = _pull.to = max(0, _pull.x + e.delta.dy / 84 * (_pull.x > 1 ? .4 : .9));
    setState(() => _done = false);
  }

  void _drop() {
    _held = false;
    if (_pull.x < 1 || _busy) {
      _pull.to = _busy ? .72 : 0;
      return wake();
    }
    setState(() => _busy = true);
    _pull.to = .72;
    wake();
    after(1.1, () {
      setState(() {
        _busy = false;
        _done = true;
      });
      after(.16, () {
        _pull.to = 0;
        wake();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget row(String a, String b) => Container(
          height: 34,
          margin: const EdgeInsets.fromLTRB(14, 0, 14, 7),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: c.surface3, borderRadius: BorderRadius.circular(9)),
          child: Row(children: [Expanded(child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: c.text))), Text(b, style: T.bodyS.copyWith(color: c.text2))]),
        );
    final now = PullData(_pull.x, busy: _busy, done: _done, label: _busy ? t('motion.film.lookingFor') : (_pull.x >= 1 ? t('motion.film.letGo') : t('motion.film.pull')));
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _drag,
      onVerticalDragEnd: (_) => _drop(),
      onVerticalDragCancel: _drop,
      child: LayoutBuilder(
        builder: (context, size) => Container(
          height: min(size.maxHeight, 236),
          decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: c.lineStrong)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                top: 44 + _pull.x * now.room,
                child: Column(children: [
                  Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 8), child: Row(children: [Text(t('motion.film.library'), style: T.titleM.copyWith(color: c.text)), const Spacer(), if (_done) Text(t('motion.film.justNow'), style: T.bodyS.copyWith(color: c.text2))])),
                  row('Alice in Wonderland', '12%'),
                  row('The Time Machine', t('motion.film.new')),
                ]),
              ),
              Positioned(left: 0, right: 0, top: 44, child: SoapPullRefresh(now)),
              Container(height: 43, decoration: BoxDecoration(border: Border(bottom: BorderSide(color: c.line))), child: Row(children: [const SizedBox(width: 14), A4Icon(A4Icons.list, size: 20, color: c.icon), const Spacer(), A4Icon(A4Icons.search, size: 20, color: c.icon), const SizedBox(width: 14)])),
            ]),
          ),
        ),
      ),
    );
  }
}
