import 'dart:io';

import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'about_screen.dart';
import 'app.dart';
import 'buddies.dart';
import 'motion_settings.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'sync_screen.dart';
import 'tabs_screen.dart';
import 'widgets.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: app.settings,
    builder: (context, _) {
      final c = context.c, s = app.settings;
      return ColoredBox(
        color: c.canvas,
        child: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 100),
            children: [
              for (final w in [
                const SizedBox(height: 40),
                Text(
                  'all4one',
                  textAlign: TextAlign.center,
                  style: T.display.copyWith(color: c.text),
                ),
                const SizedBox(height: 4),
                Text(
                  'Books stay on this device',
                  textAlign: TextAlign.center,
                  style: T.bodyS.copyWith(color: c.text2),
                ),
                const SizedBox(height: 28),
                A4Row(
                  'Incognito mode',
                  icon: A4Icons.glasses,
                  sub: 'Pauses reading history and stats',
                  on: s.incognito,
                  onTap: () => s.set('incognito', !s.incognito),
                ),
                const Rule(),
                A4Row('Edit tabs', icon: A4Icons.tag, sub: 'Group your library your way', chevron: true, onTap: () => goTo(const TabsScreen())),
                A4Row(
                  'Reading buddy',
                  icon: A4Icons.sparkles,
                  sub: s.buddyOn ? '${buddyNames[s.buddy]} · walks along while you listen' : 'Off',
                  chevron: true,
                  onTap: () => goTo(const BuddySettings()),
                ),
                A4Row('Sync', icon: A4Icons.refreshCw, sub: syncLine(), chevron: true, onTap: () => goTo(const SyncScreen())),
                const Rule(),
                A4Row('Settings', icon: A4Icons.settings, plain: true, onTap: () => goTo(const SettingsScreen())),
                A4Row('About', icon: A4Icons.info, onTap: () => goTo(const AboutScreen())),
                A4Row('Help', icon: A4Icons.circleHelp, onTap: () => goTo(const HelpScreen())),
              ])
                Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: SizedBox(width: double.infinity, child: w),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Topic {
  const _Topic(this.title, this.sub, this.icon, this.page);
  final String title, sub;
  final IconPaths icon;
  final Widget page;
}

final _topics = [
  _Topic('General', Platform.isAndroid ? 'App language, notifications, daily reminder' : 'App language, messages, incognito mode', A4Icons.slidersHorizontal, const GeneralSettings()),
  _Topic('Appearance', 'Theme, cover size, date format', A4Icons.sun, AppearanceSettings()),
  _Topic('Animations', 'How lively it is, styles, sound words', A4Icons.sparkles, MotionSettings()),
  _Topic('Library', 'Tabs, import folders, file types', A4Icons.libraryBig, LibrarySettings()),
  _Topic('Reader', 'Reading mode, display, navigation', A4Icons.bookOpen, ReaderSettings()),
  _Topic('Listening', 'Voices, speed, sleep timer, reading buddy', A4Icons.headphones, ListeningSettings()),
  _Topic('Sync and Pro', 'Progress, stats, notes and tabs across devices', A4Icons.refreshCw, SyncScreen()),
  _Topic('Storage', 'Books on this device, cached narration', A4Icons.download, StorageSettings()),
  _Topic('Privacy', 'App lock, what leaves this device', A4Icons.shield, PrivacySettings()),
  _Topic('About', 'Version, licences', A4Icons.info, AboutScreen()),
];

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  int _at = 1;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final bar = TopBar(
      'Settings',
      actions: [
        MoreBtn(
          () => [
            MenuItem('Put every setting back', A4Icons.rotateCcw, () async {
              if (await confirm(context, title: 'Put every setting back?', body: 'Your books, tabs, places and notes stay as they are.', yes: 'Put back')) {
                app.settings.reset();
                showNote('Settings are back to how they came');
              }
            }),
          ],
        ),
      ],
    );
    if (MediaQuery.sizeOf(context).width < 1000) {
      return A4Page(
        bar: bar,
        children: [for (final t in _topics) A4Row(t.title, sub: t.sub, icon: t.icon, onTap: () => goTo(t.page))],
      );
    }
    return ColoredBox(
      color: c.canvas,
      child: Row(
        children: [
          SizedBox(
            width: 340,
            child: Column(
              children: [
                bar,
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      for (final (i, t) in _topics.indexed)
                        DecoratedBox(
                          decoration: BoxDecoration(color: i == _at ? c.surface2 : null, borderRadius: BorderRadius.circular(16)),
                          child: A4Row(t.title, sub: t.sub, icon: t.icon, onTap: () => setState(() => _at = i)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, color: c.line),
          Expanded(
            child: InPane(
              child: KeyedSubtree(key: ValueKey(_at), child: _topics[_at].page),
            ),
          ),
        ],
      ),
    );
  }
}
