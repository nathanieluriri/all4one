import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/widgets.dart' show NoteLayer;
import 'art.dart';
import 'control.dart';
import 'fx.dart';
import 'stage.dart';
import 'style.dart';
import 'words.dart';

/// A control with a toy to play with. With [look] it wears that and not what the reader chose.
class ControlLive extends StatefulWidget {
  const ControlLive(this.control, {super.key, this.toy, this.role = FxRole.read});
  final Control control;
  final Toy? toy;
  final FxRole role;
  @override
  State<ControlLive> createState() => ControlLiveState();
}

class ControlLiveState extends State<ControlLive> {
  late final Toy toy = widget.toy ?? Toy(role: widget.role);
  Film get film => widget.control.film!;

  @override
  void initState() {
    super.initState();
    film.start?.call(toy);
    if (widget.toy == null) film.pose?.call(toy);
  }

  @override
  void dispose() {
    if (widget.toy == null) toy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([toy, toy.text]),
        // Some have a real text field in them, which wants to stand on a Material.
        builder: (context, _) => Material(type: MaterialType.transparency, textStyle: DefaultTextStyle.of(context).style, child: film.show?.call(context, toy) ?? widget.control.wear(film.data(toy)) ?? const SizedBox()),
      );
}

/// Plays what a film's script says, with a finger that touches like a real one.
class FilmRun implements Finger {
  FilmRun(this.film, this.toy, this.box);
  final Film film;
  @override
  final Toy toy;
  final RenderBox? Function() box;
  static int _pointers = 9000;

  /// The finger that is down now. Several films may play at once, each with its own.
  int? _pointer;
  late final List<Act> _acts = [...film.acts]..sort((a, b) => a.$1.compareTo(b.$1));
  double t = 0;
  int _next = 0;
  Offset _at = Offset.zero;
  bool get over => _next >= _acts.length;

  /// Moves on by [dt] and does what is due. Call it before the stage moves.
  void step(double dt) {
    t += dt;
    while (_next < _acts.length && _acts[_next].$1 <= t + 1e-9) {
      _acts[_next++].$2(this);
    }
  }

  Offset _to(double x, double y) {
    final b = box();
    return b == null ? Offset.zero : b.localToGlobal(Offset(b.size.width * x, b.size.height * y));
  }

  Duration get _when => Duration(microseconds: (t * 1e6).round());
  void _send(PointerEvent e) => GestureBinding.instance.handlePointerEvent(e);

  @override
  void down([double x = .5, double y = .5]) {
    stop();
    _send(PointerDownEvent(pointer: _pointer = ++_pointers, position: _at = _to(x, y), timeStamp: _when));
  }

  @override
  void move(double x, double y) {
    if (_pointer == null) return;
    final to = _to(x, y);
    _send(PointerMoveEvent(pointer: _pointer!, position: to, delta: to - _at, timeStamp: _when));
    _at = to;
  }

  @override
  void up() {
    if (_pointer case final p?) _send(PointerUpEvent(pointer: p, position: _at, timeStamp: _when));
    _pointer = null;
  }

  /// Takes the finger away without pressing anything, when the film ends before its script does.
  void stop() {
    if (_pointer case final p?) _send(PointerCancelEvent(pointer: p, position: _at, timeStamp: _when));
    _pointer = null;
  }

  @override
  void type(String text) {
    final all = toy.text.text + text;
    toy.text.value = TextEditingValue(text: all, selection: TextSelection.collapsed(offset: all.length));
  }

  @override
  void enter() => FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>()?.performAction(TextInputAction.done);
}

/// One control alone on a page that has all the app has round it, so that it can be filmed.
class FilmPage extends StatefulWidget {
  const FilmPage(this.control, {super.key, required this.colors, required this.look, this.role = FxRole.read, this.seed = 7});
  final Control control;
  final A4Colors colors;
  final MotionLook look;
  final FxRole role;
  final int seed;
  @override
  State<FilmPage> createState() => FilmPageState();
}

class FilmPageState extends State<FilmPage> {
  final _key = GlobalKey();
  late final toy = Toy(role: widget.role);
  late final film = FilmRun(widget.control.film!, toy, () => _key.currentContext?.findRenderObject() as RenderBox?);

  @override
  void initState() {
    super.initState();
    stage.reset(widget.seed);
  }

  @override
  void dispose() {
    toy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors, f = widget.control.film!;
    return A4Theme(
      colors: c,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(brightness: c.dark ? Brightness.dark : Brightness.light, fontFamily: 'Reddit Sans', fontFamilyFallback: T.letters, scaffoldBackgroundColor: c.canvas),
        builder: (context, child) => Motion(look: widget.look, child: FxOverlay(child: NoteLayer(child: child!))),
        home: Builder(
          builder: (context) => Material(
            color: c.canvas,
            child: DefaultTextStyle(
              style: T.bodyM.copyWith(color: c.text),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: f.width ?? f.size.width - 24),
                  child: KeyedSubtree(child: SizedBox(key: _key, width: f.width, child: ControlLive(widget.control, toy: toy))),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Plays the film again and again, for measuring.
  void loop() {
    final run = FilmRun(widget.control.film!, toy, film.box);
    var last = Duration.zero;
    void next(Duration now) {
      if (!mounted) return;
      if (last != Duration.zero) run.step((now - last).inMicroseconds / 1e6);
      last = now;
      if (run.over && !stage.running) return loop();
      SchedulerBinding.instance.scheduleFrameCallback(next);
    }

    SchedulerBinding.instance.scheduleFrameCallback(next);
  }

  /// Runs up to [moment] in the live app and stops every clock there.
  Future<void> hold(double moment) async {
    await Words.use(widget.look.words);
    await ArtBook.settled();
    stage.manual = true;
    while (film.t < moment && mounted) {
      film.step(1 / 60);
      stage.advance(1 / 60);
      setState(() {});
      await SchedulerBinding.instance.endOfFrame;
    }
    timeDilation = 1e6;
  }
}

/// Films a control in the running app and stops at [moment], for pictures of the real thing.
Future<void> openFilm(BuildContext context, Control control, double moment, FxRole role) {
  final page = GlobalKey<FilmPageState>();
  return Navigator.of(context, rootNavigator: true).push(PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    pageBuilder: (context, _, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => moment < 0 ? page.currentState?.loop() : page.currentState?.hold(moment));
      return FilmPage(control, key: page, colors: context.c, look: Motion.of(context), role: role);
    },
  ));
}
