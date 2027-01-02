import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/haptics.dart';
import '../motion/style.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'devices.dart';
import 'library_screen.dart';
import 'mates_screen.dart';
import 'more_screen.dart';
import 'shell.dart';
import 'tabs_screen.dart';
import 'widgets.dart';

final sideMenu = GlobalKey<SideMenuState>();

/// The menu that pushes the page aside. It follows the finger both ways.
class SideMenu extends StatefulWidget {
  const SideMenu({super.key, required this.child});
  final Widget child;
  @override
  State<SideMenu> createState() => SideMenuState();
}

class SideMenuState extends State<SideMenu> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this);
  bool get shown => _c.value > 0;
  double get _wide => min(320, MediaQuery.sizeOf(context).width * .84);

  void _go(double to, [double speed = 0]) {
    final still = Motion.read(context).reduced, left = (to - _c.value).abs();
    if (to == 1 && _c.value < 1) Haptic.beat();
    _c.animateTo(to, duration: Duration(milliseconds: still ? 0 : (320 * left / (1 + speed.abs() / 2000)).round().clamp(90, 320)), curve: Curves.easeOutCubic);
  }

  void open() => _go(1);
  void close() => _go(0);

  void drag(DragUpdateDetails d) => _c.value += d.primaryDelta! / _wide;
  void dragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    _go(v.abs() > 350 ? (v > 0 ? 1 : 0) : _c.value > .5 ? 1 : 0, v);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final k = _c.value, w = _wide, c = context.c;
          return PopScope(
            canPop: k == 0,
            onPopInvokedWithResult: (did, _) => did ? null : close(),
            child: ColoredBox(
              color: k == 0 ? c.canvas : c.surface2,
              child: Stack(children: [
                if (k > 0)
                  Transform.translate(
                    offset: Offset(-w * .35 * (1 - k), 0),
                    child: Opacity(opacity: k, child: SizedBox(width: w, height: double.infinity, child: GestureDetector(onHorizontalDragUpdate: drag, onHorizontalDragEnd: dragEnd, child: _Inside(close)))),
                  ),
                Transform.translate(
                  offset: Offset(w * k, 0),
                  child: Transform.scale(
                    scale: 1 - .05 * k,
                    alignment: Alignment.centerLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(30 * k),
                      clipBehavior: k == 0 ? Clip.none : Clip.antiAlias,
                      child: Stack(children: [
                        ExcludeFocus(excluding: k > 0, child: ExcludeSemantics(excluding: k > 0, child: child)),
                        if (k > 0)
                          Positioned.fill(
                            child: Semantics(
                              label: t('menu.close'),
                              button: true,
                              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: close, onHorizontalDragUpdate: drag, onHorizontalDragEnd: dragEnd, child: ColoredBox(color: Colors.black.withValues(alpha: .35 * k))),
                            ),
                          ),
                      ]),
                    ),
                  ),
                ),
              ]),
            ),
          );
        },
        child: widget.child,
      );
}

IconPaths shelfIcon(ShelfTab t) => switch (t.id) {
      'all' => A4Icons.libraryBig,
      'unsorted' => A4Icons.folderInput,
      'reading' => A4Icons.bookOpen,
      'listening' => A4Icons.headphones,
      _ => A4Icons.tag,
    };

class _Inside extends StatelessWidget {
  const _Inside(this.close);
  final VoidCallback close;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.lib, libraryShelf, shownDevice]),
        builder: (context, _) {
          final c = context.c;
          void then(VoidCallback go) {
            close();
            go();
          }

          Widget row(String name, IconPaths icon, VoidCallback go, {int? count, bool on = false}) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
                child: Tap(
                  radius: 24,
                  selected: count == null ? null : on,
                  label: count == null ? name : '$name, $count',
                  onTap: () => then(go),
                  child: Ink(
                    decoration: BoxDecoration(color: on ? c.accentBox : null, borderRadius: BorderRadius.circular(24)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(children: [
                        A4Icon(icon, size: 22, color: on ? c.onAccentBox : c.icon),
                        const SizedBox(width: 16),
                        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.titleS.copyWith(color: on ? c.onAccentBox : c.text))),
                        if (count != null) Text('$count', style: T.labelM.copyWith(color: on ? c.onAccentBox : c.text3)),
                      ]),
                    ),
                  ),
                ),
              );

          return Material(
            type: MaterialType.transparency,
            child: SafeArea(
              right: false,
              child: ListView(padding: const EdgeInsets.only(bottom: 20), children: [
                Padding(padding: const EdgeInsets.fromLTRB(28, 18, 20, 14), child: Semantics(header: true, child: Text('one4all', style: T.headline.copyWith(color: c.text)))),
                for (final s in app.lib.tabs)
                  row(s.title, shelfIcon(s), () => showShelf(s.id), count: app.lib.inTab(s).length, on: shownDevice.value == null && currentShelf?.id == s.id),
                row(t('library.editTabs'), A4Icons.pencilLine, () => goTo(const TabsScreen())),
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Rule()),
                row(t('library.addFiles'), A4Icons.plus, addBooks),
                row(t('library.addFolder'), A4Icons.folderPlus, () => addBooks(folder: true)),
                const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Rule()),
                row(t(app.mates.all.isEmpty ? 'far.add' : 'settings.mates.title'), A4Icons.smartphone, () => goTo(const MatesScreen())),
                row(t('more.settings'), A4Icons.settings, () => goTo(const SettingsScreen())),
              ]),
            ),
          );
        },
      );
}
