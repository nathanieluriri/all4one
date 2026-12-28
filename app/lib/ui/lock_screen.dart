import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  String? _wrong;
  int _tries = 0;
  DateTime? _wait;

  void _try() {
    if (_wait != null && DateTime.now().isBefore(_wait!)) return;
    if (checkPin(_pin.text, app.settings.pinHash!)) return widget.onOpen();
    _tries++;
    if (_tries % 5 == 0) _wait = DateTime.now().add(const Duration(seconds: 30));
    setState(() => _wrong = _tries % 5 == 0 ? 'Not right five times. Wait half a minute' : 'That PIN isn\'t right');
    _pin.clear();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (context) => Material(
            color: c.canvas,
            child: Center(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: 280,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'all4one',
                        textAlign: TextAlign.center,
                        style: T.display.copyWith(color: c.text),
                      ),
                      const SizedBox(height: 28),
                      Center(child: A4Icon2(A4Icons.lock, c.text2)),
                      const SizedBox(height: 16),
                      Field(controller: _pin, label: 'Your PIN', secret: true, number: true, auto: true, onSubmit: (_) => _try()),
                      if (_wrong != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(_wrong!, style: T.bodyS.copyWith(color: c.error)),
                        ),
                      const SizedBox(height: 16),
                      A4Button('Open', _try, expand: true),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
