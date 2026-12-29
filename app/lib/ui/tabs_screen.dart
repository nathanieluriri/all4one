import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart';
import '../motion/style.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// "Add 2 books to": returns whether anything was added.
Future<bool> addToTabs(BuildContext context, Set<String> ids) async => await openSheet<bool>(context, (_) => _AddSheet(ids), tall: true) ?? false;

Future<ShelfTab?> newTab(BuildContext context) async {
  final name = await askText(context, t('tabs.new'), hint: t('tabs.name'), yes: t('common.add'));
  return name == null || name.isEmpty ? null : app.lib.addTab(name);
}

class _AddSheet extends StatefulWidget {
  const _AddSheet(this.ids);
  final Set<String> ids;
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _on = <String>{};
  final _fresh = <ShelfTab>[];

  Future<void> _new() async {
    final tab = await newTab(context);
    if (tab == null || !mounted) return;
    setState(() {
      _fresh.add(tab);
      _on.add(tab.id);
    });
  }

  Widget _bubbles(List<ShelfTab> list, Set<String> have) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Placed(
            Place.shelves,
            TagsData([for (final tab in list) Option(tab.title, count: app.lib.inTab(tab).length)], {for (final (n, tab) in list.indexed) if (_on.contains(tab.id) || have.contains(tab.id)) n}, (n) {
              final id = list[n].id;
              if (have.contains(id)) return showNote(t('tabs.hasIt', {'tab': list[n].title}));
              setState(() => _on.contains(id) ? _on.remove(id) : _on.add(id));
            }),
            plain: (_, _) => const SizedBox(),
          ),
          A4Button(t('tabs.new'), _new, icon: A4Icons.plus, look: Look.text),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final c = context.c, lib = app.lib;
    final n = widget.ids.length;
    final list = lib.tabs.where((tab) => !tab.auto).toList();
    final have = {
      for (final tab in list)
        if (widget.ids.every(tab.items.contains)) tab.id,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(t('tabs.addTo', {'n': n}), sub: t('tabs.addTo.body')),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(top: 8),
            children: Motion.of(context).at(Place.shelves) != null ? [_bubbles(list, have)] : [
              for (final tab in list)
                Tap(
                  onTap: have.contains(tab.id) ? null : () => setState(() => _on.contains(tab.id) ? _on.remove(tab.id) : _on.add(tab.id)),
                  label: have.contains(tab.id) ? t('tabs.hasIt', {'tab': tab.title}) : tab.title,
                  selected: _on.contains(tab.id) || have.contains(tab.id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          CheckMark(_on.contains(tab.id) || have.contains(tab.id), dim: have.contains(tab.id)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(_fresh.contains(tab) ? t('tabs.fresh', {'tab': tab.title}) : tab.title, style: T.bodyL.copyWith(color: c.text)),
                          ),
                          Text(have.contains(tab.id) ? t('tabs.already') : '${lib.inTab(tab).length}', style: T.bodyM.copyWith(color: c.text2)),
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
                ),
              Tap(
                onTap: _new,
                child: SizedBox(
                  height: 56,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Padding(padding: const EdgeInsets.all(4), child: A4Icon2(A4Icons.plus, c.accent)),
                        const SizedBox(width: 12),
                        Text(t('tabs.new'), style: T.bodyL.copyWith(color: c.accent)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: A4Button(
            t('tabs.addBooks', {'n': n}),
            _on.isEmpty
                ? null
                : () {
                    final before = lib.placeInTabs(widget.ids, _on);
                    final names = [
                      for (final tab in lib.tabs)
                        if (_on.contains(tab.id)) tab.title,
                    ];
                    Navigator.pop(context, true);
                    showNote(
                      names.length == 1 ? t('tabs.addedToOne', {'n': n, 'tab': names.first}) : t('tabs.addedToMany', {'n': n, 'tabs': t('common.tabs', {'n': names.length})}),
                      action: t('common.undo'),
                      onAction: () => lib.undoTabs(before),
                    );
                  },
            expand: true,
          ),
        ),
      ],
    );
  }
}

class CheckMark extends StatelessWidget {
  const CheckMark(this.on, {super.key, this.dim = false, this.place = Place.check});
  final bool on, dim;
  final Place place;
  @override
  Widget build(BuildContext context) => Placed(place, CheckData(on, dim: dim), plain: (context, _) => _plain(context));

  Widget _plain(BuildContext context) {
    final c = context.c;
    return Container(
      width: 20,
      height: 20,
      margin: const EdgeInsets.all(6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? (dim ? c.surface3 : c.accent) : null,
        borderRadius: BorderRadius.circular(4),
        border: on ? null : Border.all(color: c.icon, width: 1.8),
      ),
      child: on ? A4Icon2(A4Icons.check, dim ? c.text3 : c.onAccent, size: 14) : null,
    );
  }
}

class TabsScreen extends StatelessWidget {
  const TabsScreen({super.key});

  static void _move(int from, int to) {
    app.lib.tabs.insert(to, app.lib.tabs.removeAt(from));
    app.lib.saveTabs();
  }

  static List<Widget> _about(BuildContext context, ShelfTab tab) {
    final c = context.c, lib = app.lib;
    return [
      Expanded(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tab.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.bodyL.copyWith(color: c.text),
            ),
            Text(
              switch ((tab.kind, t('common.books', {'n': lib.inTab(tab).length}))) {
                (TabKind.all, final books) => t('tabs.fillsItself', {'books': books}),
                (TabKind.unsorted, final books) => t('tabs.booksInNone', {'books': books}),
                (_, final books) => books,
              },
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: T.bodyS.copyWith(color: c.text2),
            ),
          ],
        ),
      ),
      IconBtn(A4Icons.pencil, t('tabs.rename', {'tab': tab.title}), () async {
        final name = await askText(context, t('tabs.rename.title'), text: tab.title);
        if (name == null || name.isEmpty || name == tab.title) return;
        tab.name = name;
        lib.saveTabs();
      }),
      IconBtn(A4Icons.trash2, t('tabs.delete', {'tab': tab.title}), () {
        final at = lib.tabs.indexOf(tab);
        lib.removeTab(tab);
        showNote(
          t('tabs.deleted', {'tab': tab.title}),
          action: t('common.undo'),
          onAction: () {
            lib.tabs.insert(at, tab);
            lib.saveTabs();
          },
        );
      }),
    ];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.lib, app.settings]),
    builder: (context, _) {
      final c = context.c, lib = app.lib;
      return A4Page(
        bar: TopBar(t('library.editTabs')),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text(t('tabs.intro'), style: T.bodyM.copyWith(color: c.text2)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Placed(
              Place.sort,
              SortData([for (final tab in lib.tabs) (id: tab.id, label: tab.title, child: Row(children: _about(context, tab)))], _move, height: 24 + 40 * grow(context)),
              plain: (context, d) => ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                proxyDecorator: (w, _, _) => Material(color: c.surface3, borderRadius: BorderRadius.circular(12), child: w),
                onReorderItem: _move,
                children: [
                  for (final (i, tab) in lib.tabs.indexed)
                    SizedBox(
                      key: ValueKey(tab.id),
                      height: d.height,
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: i,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: SizedBox(width: 48, height: 64, child: Center(child: A4Icon2(A4Icons.gripVertical, c.text2))),
                            ),
                          ),
                          ..._about(context, tab),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                A4Button(
                  t('tabs.add'),
                  () => newTab(context),
                  icon: A4Icons.plus,
                  look: Look.tonal,
                ),
                A4Button(t('tabs.restore'), () {
                  lib.restoreTabs();
                  showNote(t('tabs.restored'));
                }, look: Look.text),
              ],
            ),
          ),
          const Rule(),
          A4Row(
            t('tabs.sort'),
            icon: A4Icons.folderInput,
            sub: t('tabs.sort.body'),
            on: app.settings.sortImports,
            onTap: () => app.settings.set('sortImports', !app.settings.sortImports),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              t('tabs.foot'),
              style: T.bodyS.copyWith(color: c.text3),
            ),
          ),
        ],
      );
    },
  );
}
