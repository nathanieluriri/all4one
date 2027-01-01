import 'dart:io';

import '../data/lang.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'about_screen.dart';
import 'app.dart';
import 'buddies.dart';
import 'hold_card.dart';
import 'mates_screen.dart';
import 'motion_settings.dart';
import 'nook.dart';
import 'settings_screen.dart';
import 'shell.dart';
import 'storage_settings.dart' show nearlyFull;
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
                const Center(child: Nook(scale: .55)),
                const SizedBox(height: 4),
                Text(
                  t('more.stays'),
                  textAlign: TextAlign.center,
                  style: T.bodyS.copyWith(color: c.text2),
                ),
                const SizedBox(height: 28),
                A4Row(
                  t('settings.incognito'),
                  icon: A4Icons.glasses,
                  sub: t('settings.incognitoSub'),
                  on: s.incognito,
                  place: Place.focus,
                  onTap: () => s.set('incognito', !s.incognito),
                ),
                const Rule(),
                A4Row(t('more.tabs'), icon: A4Icons.tag, sub: t('more.tabsSub'), chevron: true, onTap: () => goTo(const TabsScreen())),
                A4Row(
                  t('buddy.title'),
                  icon: A4Icons.sparkles,
                  sub: s.buddyOn ? t('more.buddySub', {'buddy': buddyNames[s.buddy]!}) : t('common.off'),
                  chevron: true,
                  onTap: () => goTo(const BuddySettings()),
                ),
                A4Row(t('settings.leaves.sync'), icon: A4Icons.refreshCw, sub: syncLine(), chevron: true, onTap: () => goTo(const SyncScreen())),
                const Rule(),
                A4Row(t('more.settings'), icon: A4Icons.settings, plain: true, onTap: () => goTo(const SettingsScreen())),
                A4Row(t('about.title'), icon: A4Icons.info, onTap: () => goTo(const AboutScreen())),
                A4Row(t('about.help'), icon: A4Icons.circleHelp, onTap: () => goTo(const HelpScreen())),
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
  const _Topic(this.name, this.icon, this.page);
  final String name;
  String get title => t(name == 'motion' ? 'motion.title' : name == 'about' ? 'about.title' : 'settings.$name.title');
  String get sub => name == 'storage' && nearlyFull() ? t('more.topic.storage.full') : t('more.topic.$name${name == 'general' && Platform.isAndroid ? '.phone' : ''}');
  final IconPaths icon;
  final Widget page;
}

final _topics = [
  _Topic('general', A4Icons.slidersHorizontal, const GeneralSettings()),
  _Topic('appearance', A4Icons.sun, AppearanceSettings()),
  _Topic('motion', A4Icons.sparkles, MotionSettings()),
  _Topic('library', A4Icons.libraryBig, LibrarySettings()),
  _Topic('reader', A4Icons.bookOpen, ReaderSettings()),
  _Topic('listening', A4Icons.headphones, ListeningSettings()),
  _Topic('sync', A4Icons.refreshCw, SyncScreen()),
  _Topic('mates', A4Icons.heart, MatesScreen()),
  _Topic('storage', A4Icons.download, StorageSettings()),
  _Topic('privacy', A4Icons.shield, PrivacySettings()),
  _Topic('about', A4Icons.info, AboutScreen()),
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
      t('more.settings'),
      actions: [
        MoreBtn(
          () => [
            MenuItem(t('more.reset'), A4Icons.rotateCcw, () => holdTo(
                  context,
                  Place.bigReset,
                  title: t('more.resetAsk'),
                  body: t('more.resetBody'),
                  label: t('more.resetHold'),
                  yes: t('common.putBack'),
                  done: t('more.resetDone'),
                  danger: false,
                  run: app.settings.reset,
                )),
          ],
        ),
      ],
    );
    if (MediaQuery.sizeOf(context).width < 1000) {
      return A4Page(
        bar: bar,
        children: [for (final x in _topics) A4Row(x.title, sub: x.sub, icon: x.icon, onTap: () => goTo(x.page))],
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
                      for (final (i, x) in _topics.indexed)
                        DecoratedBox(
                          decoration: BoxDecoration(color: i == _at ? c.surface2 : null, borderRadius: BorderRadius.circular(16)),
                          child: A4Row(x.title, sub: x.sub, icon: x.icon, onTap: () => setState(() => _at = i)),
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
