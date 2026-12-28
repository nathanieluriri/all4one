import 'settings_screen.dart';
import 'widgets.dart';

String syncLine() => 'Pro · keep your place on every device';

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});
  @override
  Widget build(BuildContext context) => SettingsPage('Sync and Pro', (context, s) => const []);
}
