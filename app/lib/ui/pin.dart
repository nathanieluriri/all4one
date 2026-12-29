import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../data/lang.dart';
import '../data/library.dart' show newId;
import '../data/settings.dart';
import '../motion/data.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

String hashPin(String pin, String salt) {
  List<int> h = utf8.encode('$salt:$pin');
  for (var i = 0; i < 20000; i++) {
    h = sha256.convert(h).bytes;
  }
  return '$salt:${base64Url.encode(h)}';
}

bool checkPin(String pin, String stored) => hashPin(pin, stored.split(':').first) == stored;

/// How many digits the PIN has, so that the lock opens after the last one. 0 when it has letters, which older versions
/// allowed on computers, and null while nobody knows.
int? pinLong(Settings s) => s.raw('pinLong') as int?;

void keepPin(Settings s, String? pin) {
  notePin(s, pin);
  s.set('pinHash', pin == null ? null : hashPin(pin, newId()));
}

void notePin(Settings s, String? pin) => s.note('pinLong', pin == null ? null : (RegExp(r'^\d+$').hasMatch(pin) ? pin.length : 0));

/// The boxes, the castle or, without animations, a plain field for a PIN.
class PinEntry extends StatefulWidget {
  const PinEntry(this.data, {super.key, this.place = Place.pin, this.hint});
  final PinData data;
  final Place place;
  final String? hint;
  @override
  State<PinEntry> createState() => _PinEntryState();
}

class _PinEntryState extends State<PinEntry> {
  late final _text = TextEditingController(text: widget.data.value);

  @override
  void didUpdateWidget(PinEntry old) {
    super.didUpdateWidget(old);
    final now = widget.data.value;
    if (_text.text != now) _text.value = TextEditingValue(text: now, selection: TextSelection.collapsed(offset: now.length));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Placed(
        widget.place,
        widget.data,
        plain: (context, d) => Field(controller: _text, label: d.label, hint: widget.hint, secret: d.secret, number: true, auto: d.auto, onChanged: d.onChanged, onSubmit: (_) => d.onSubmit?.call()),
      );
}

/// Asks for a new PIN, twice, and keeps it.
Future<void> choosePin(BuildContext context) async {
  if (await openSheet<bool>(context, (_) => const _NewPin(), tall: true) ?? false) showNote(t('settings.privacy.pinSet'));
}

/// Asks for the PIN before the lock is taken away.
Future<void> dropPin(BuildContext context) async {
  if (await openSheet<bool>(context, (_) => const _OldPin(), tall: true) ?? false) showNote(t('settings.privacy.pinOff'));
}

/// The end of [Place.pin]'s finisher.
Duration _finish(BuildContext context) => Duration(milliseconds: Motion.read(context).on && !Motion.read(context).reduced ? 850 : 0);

class _Pages extends StatelessWidget {
  const _Pages(this.title, this.body, this.children);
  final String title, body;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), children: [
        Semantics(header: true, child: Text(title, style: T.titleL.copyWith(color: context.c.text))),
        const SizedBox(height: 4),
        Text(body, style: T.bodyM.copyWith(color: context.c.text2)),
        const SizedBox(height: 16),
        ...children,
      ]);
}

class _Says extends StatelessWidget {
  const _Says(this.text);
  final String? text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: 22 * grow(context)),
          child: Semantics(liveRegion: true, child: Text(text ?? '', textAlign: TextAlign.center, style: T.bodyM.copyWith(color: context.c.error))),
        ),
      );
}

class _NewPin extends StatefulWidget {
  const _NewPin();
  @override
  State<_NewPin> createState() => _NewPinState();
}

class _NewPinState extends State<_NewPin> {
  String _one = '', _two = '';
  bool _again = false;
  PinState _state = PinState.typing;

  void _next() {
    if (_one.length >= 4) setState(() => _again = true);
  }

  void _typed(String v) {
    if (_state == PinState.right) return;
    setState(() {
      _two = v;
      if (v.isNotEmpty) _state = PinState.typing;
    });
    if (v.length >= _one.length) unawaited(_check());
  }

  Future<void> _check() async {
    if (_two.isEmpty || _state == PinState.right) return;
    if (_one != _two) {
      Haptic.beat();
      return setState(() => _state = PinState.wrong);
    }
    setState(() => _state = PinState.right);
    keepPin(app.settings, _one);
    await Future<void>.delayed(_finish(context));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => _again
      ? _Pages(t('settings.privacy.pinAgain'), t('settings.privacy.pinAgainBody'), [
          const SizedBox(height: 14),
          PinEntry(PinData(_two, length: _one.length, state: _state, auto: true, label: t('settings.privacy.pinAgain'), onChanged: _typed, onSubmit: _check), key: const ValueKey('again')),
          _Says(_state == PinState.wrong ? t('settings.privacy.pinDiffers') : null),
          const SizedBox(height: 8),
          Center(
            child: A4Button(t('settings.privacy.pinOther'), _state == PinState.right ? null : () => setState(() {
              _again = false;
              _one = _two = '';
              _state = PinState.typing;
            }), look: Look.text),
          ),
        ])
      : _Pages(t('settings.privacy.pinChoose'), t('settings.privacy.pinChooseBody'), [
          PinEntry(PinData(_one, auto: true, label: t('settings.privacy.pinChoose'), onChanged: (v) => setState(() => _one = v), onSubmit: _next), place: Place.pinNew, hint: t('settings.privacy.pinHint'), key: const ValueKey('new')),
          const SizedBox(height: 14),
          A4Button(t('common.next'), _one.length < 4 ? null : _next, expand: true),
        ]);
}

class _OldPin extends StatefulWidget {
  const _OldPin();
  @override
  State<_OldPin> createState() => _OldPinState();
}

class _OldPinState extends State<_OldPin> {
  final _field = TextEditingController();
  late final _long = pinLong(app.settings);
  String _pin = '';
  PinState _state = PinState.typing;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _typed(String v) {
    if (_state == PinState.right) return;
    setState(() {
      _pin = v;
      if (v.isNotEmpty) _state = PinState.typing;
    });
    if (_long != null && v.length == _long) unawaited(_check());
  }

  Future<void> _check() async {
    if (_pin.isEmpty || _state == PinState.right) return;
    if (!checkPin(_pin, app.settings.pinHash!)) {
      Haptic.beat();
      _field.clear();
      return setState(() => _state = PinState.wrong);
    }
    setState(() => _state = PinState.right);
    await Future<void>.delayed(_finish(context));
    if (!mounted) return;
    keepPin(app.settings, null);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => _Pages(t('settings.privacy.pinDrop'), t('settings.privacy.pinDropBody'), [
        const SizedBox(height: 8),
        if ((_long ?? 0) > 0)
          PinEntry(PinData(_pin, state: _state, auto: true, label: t('settings.privacy.pin'), onChanged: _typed, onSubmit: _check))
        else
          Field(controller: _field, label: t('settings.privacy.pin'), secret: true, auto: true, onChanged: _typed, onSubmit: (_) => _check()),
        _Says(_state == PinState.wrong ? t('settings.privacy.pinWrong') : null),
        const SizedBox(height: 8),
        A4Button(t('common.turnOff'), _pin.isEmpty ? null : _check, look: Look.tonal, expand: true),
      ]);
}
