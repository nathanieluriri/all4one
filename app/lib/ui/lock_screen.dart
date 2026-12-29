import 'dart:async';
import 'dart:math';

import '../data/lang.dart';
import '../motion/data.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'nook.dart';
import 'pin.dart';
import 'splash.dart';
import 'widgets.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  /// For a PIN that nobody has counted yet, or one with letters.
  final _field = TextEditingController();
  late final _long = pinLong(app.settings);
  String _pin = '';
  PinState _state = PinState.typing;

  /// The key of what went wrong.
  String? _wrong;
  int _tries = 0;

  /// Runs while nobody may try again.
  Timer? _wait, _in;
  bool _gone = false;

  /// The keyboard waits until the opening film has landed here.
  bool _opening = arrival.playing;
  void _landed() {
    if (_opening == arrival.playing) return;
    setState(() => _opening = !_opening);
    _take();
  }

  /// The page below has the keyboard until somebody takes it.
  final _scope = FocusScopeNode(debugLabel: 'lock');
  void _take() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_opening) _scope.requestFocus();
      });

  @override
  void initState() {
    super.initState();
    arrival.addListener(_landed);
    _take();
  }

  @override
  void dispose() {
    arrival.removeListener(_landed);
    _wait?.cancel();
    _in?.cancel();
    _field.dispose();
    _scope.dispose();
    super.dispose();
  }

  bool get _open => _state == PinState.right;

  void _typed(String v) {
    if (_open) return;
    setState(() {
      _pin = v;
      if (v.isEmpty) return;
      _state = PinState.typing;
      if (_wait == null) _wrong = null;
    });
    if ((_long ?? 0) > 0 && v.length == _long) _try();
  }

  void _try() {
    if (_open || _pin.isEmpty) return;
    if (_wait == null && checkPin(_pin, app.settings.pinHash!)) return _right();
    Haptic.beat();
    _field.clear();
    if (_wait == null && ++_tries % 5 == 0) {
      _wait = Timer(const Duration(seconds: 30), () => setState(() {
            _wait = _wrong = null;
            _state = PinState.typing;
          }));
    }
    setState(() {
      _state = PinState.wrong;
      _wrong = _wait == null ? 'lock.wrong' : 'lock.wrongFive';
      if (Motion.read(context).at(Place.pin) == null || (_long ?? 0) == 0) _pin = '';
    });
  }

  void _right() {
    if (_long == null) notePin(app.settings, _pin);
    _scope.unfocus();
    setState(() {
      _state = PinState.right;
      _wrong = null;
    });
    final look = Motion.read(context);
    // The lock tells when it is open. Nothing may keep the reader out if it never does.
    if (look.reduced || look.at(Place.unlock) == null) return look.reduced || look.at(Place.pin) == null ? _enter() : _later(450);
    _later(1200);
  }

  void _later(int ms) => _in = Timer(Duration(milliseconds: ms), _enter);
  void _enter() {
    if (_gone || !mounted) return;
    _gone = true;
    widget.onOpen();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [OverlayEntry(builder: (context) => _page(context))]);

  Widget _page(BuildContext context) {
    final c = context.c, media = MediaQuery.of(context), high = media.size.height - media.viewInsets.bottom - media.padding.vertical;
    // Name, boxes, button and the air between them. With a keyboard on a small phone only the lever of the lock is left.
    final wide = media.size.width, left = high - 300 * grow(context), side = high < 420 && wide > 640, lock = min(208.0, max(76.0, side ? high - 40 : left));
    final worn = Motion.of(context).at(Place.unlock) != null;
    final panel = SizedBox(
      height: worn ? lock : null,
      width: side && !worn ? 80 : min(340, wide - 40),
      child: Center(child: Placed(Place.unlock, UnlockData(open: _open, onOpened: _enter), plain: (context, d) => A4Icon2(A4Icons.lock, d.open ? c.success : c.text2))),
    );
    final form = SizedBox(
      width: 300,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Center(child: Nook(scale: .6, home: 3)),
        SizedBox(height: side ? 12 : 20),
        if (!side) ...[Center(child: panel), const SizedBox(height: 16)],
        if ((_long ?? 0) > 0)
          PinEntry(PinData(_pin, state: _state, label: t('lock.pin'), auto: !_opening, onChanged: _typed, onSubmit: _try), key: ValueKey(_opening))
        else
          Field(controller: _field, label: t('lock.pin'), secret: true, number: _long == null, key: ValueKey(_opening), auto: !_opening, onChanged: _typed, onSubmit: (_) => _try()),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: 32 * grow(context)),
          child: Center(child: Semantics(liveRegion: true, child: Text(_wrong == null ? '' : t(_wrong!), textAlign: TextAlign.center, style: T.bodyM.copyWith(color: c.error)))),
        ),
        const SizedBox(height: 4),
        A4Button(t('lock.open'), _open || _wait != null || _pin.isEmpty ? null : _try, expand: true),
      ]),
    );
    return FocusScope(
      node: _scope,
      child: Material(
        color: c.canvas,
        child: Padding(
          padding: media.viewInsets + media.padding,
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: side ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [Flexible(child: panel), const SizedBox(width: 32), form]) : form,
            ),
          ),
        ),
      ),
    );
  }
}
