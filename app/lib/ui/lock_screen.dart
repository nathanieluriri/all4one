import '../data/lang.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'nook.dart';
import 'settings_screen.dart';
import 'splash.dart';
import 'widgets.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();

  /// The key of what went wrong.
  String? _wrong;
  int _tries = 0;
  DateTime? _wait;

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
    _pin.dispose();
    _scope.dispose();
    super.dispose();
  }

  void _try() {
    if (_wait != null && DateTime.now().isBefore(_wait!)) return;
    if (checkPin(_pin.text, app.settings.pinHash!)) return widget.onOpen();
    _tries++;
    if (_tries % 5 == 0) _wait = DateTime.now().add(const Duration(seconds: 30));
    setState(() => _wrong = _tries % 5 == 0 ? 'lock.wrongFive' : 'lock.wrong');
    _pin.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (context) => FocusScope(node: _scope, child: Material(
            color: c.canvas,
            child: Center(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 280,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: Nook(scale: .6, home: 3)),
                      const SizedBox(height: 28),
                      Center(child: A4Icon2(A4Icons.lock, c.text2)),
                      const SizedBox(height: 16),
                      Field(controller: _pin, label: t('lock.pin'), secret: true, number: true, key: ValueKey(_opening), auto: !_opening, onSubmit: (_) => _try()),
                      if (_wrong != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(t(_wrong!), style: T.bodyS.copyWith(color: c.error)),
                        ),
                      const SizedBox(height: 16),
                      A4Button(t('lock.open'), _try, expand: true),
                    ],
                  ),
                ),
              ),
            ),
          )),
        ),
      ],
    );
  }
}
