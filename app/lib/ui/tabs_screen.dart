import '../data/fmt.dart';
import '../data/models.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'widgets.dart';

/// "Add 2 books to": returns whether anything was added.
Future<bool> addToTabs(BuildContext context, Set<String> ids) async => await openSheet<bool>(context, (_) => _AddSheet(ids), tall: true) ?? false;

class _AddSheet extends StatefulWidget {
  const _AddSheet(this.ids);
  final Set<String> ids;
  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  final _on = <String>{};
  final _fresh = <ShelfTab>[];

  @override
  Widget build(BuildContext context) {
    final c = context.c, lib = app.lib;
    final n = many(widget.ids.length, 'book');
    final list = lib.tabs.where((t) => !t.auto).toList();
    final have = {
      for (final t in list)
        if (widget.ids.every(t.items.contains)) t.id,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle('Add $n to', sub: 'A book can sit in more than one tab.'),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(top: 8),
            children: [
              for (final t in list)
                Tap(
                  onTap: have.contains(t.id) ? null : () => setState(() => _on.contains(t.id) ? _on.remove(t.id) : _on.add(t.id)),
                  label: have.contains(t.id) ? '${t.name}, already here' : t.name,
                  selected: _on.contains(t.id) || have.contains(t.id),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          CheckMark(_on.contains(t.id) || have.contains(t.id), dim: have.contains(t.id)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(_fresh.contains(t) ? '${t.name} · new' : t.name, style: T.bodyL.copyWith(color: c.text)),
                          ),
                          Text(have.contains(t.id) ? 'Already here' : '${lib.inTab(t).length}', style: T.bodyM.copyWith(color: c.text2)),
                          const SizedBox(width: 4),
                        ],
                      ),
                    ),
                  ),
                ),
              Tap(
                onTap: () async {
                  final name = await askText(context, 'New tab', hint: 'Name', yes: 'Add');
                  if (name == null || name.isEmpty) return;
                  final t = lib.addTab(name);
                  setState(() {
                    _fresh.add(t);
                    _on.add(t.id);
                  });
                },
                child: SizedBox(
                  height: 56,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Padding(padding: const EdgeInsets.all(4), child: A4Icon2(A4Icons.plus, c.accent)),
                        const SizedBox(width: 12),
                        Text('New tab', style: T.bodyL.copyWith(color: c.accent)),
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
            'Add $n',
            _on.isEmpty
                ? null
                : () {
                    final before = lib.placeInTabs(widget.ids, _on);
                    final names = [
                      for (final t in lib.tabs)
                        if (_on.contains(t.id)) t.name,
                    ];
                    Navigator.pop(context, true);
                    showNote(
                      'Added $n to ${names.length == 1 ? names.first : many(names.length, 'tab')}',
                      action: 'Undo',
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([app.lib, app.settings]),
    builder: (context, _) {
      final c = context.c, lib = app.lib;
      return A4Page(
        bar: const TopBar('Edit tabs'),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Text('Drag to reorder. These are the tabs across the top of your library.', style: T.bodyM.copyWith(color: c.text2)),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            proxyDecorator: (w, _, _) => Material(color: c.surface3, borderRadius: BorderRadius.circular(12), child: w),
            onReorderItem: (from, to) {
              lib.tabs.insert(to, lib.tabs.removeAt(from));
              lib.saveTabs();
            },
            children: [
              for (final (i, t) in lib.tabs.indexed)
                SizedBox(
                  key: ValueKey(t.id),
                  height: 24 + 40 * grow(context),
                  child: Row(
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: MouseRegion(
                          cursor: SystemMouseCursors.grab,
                          child: SizedBox(width: 48, height: 64, child: Center(child: A4Icon2(A4Icons.gripVertical, c.text2))),
                        ),
                      ),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.bodyL.copyWith(color: c.text),
                            ),
                            Text(
                              many(lib.inTab(t).length, 'book') +
                                  switch (t.kind) {
                                    TabKind.all => ' · fills itself',
                                    TabKind.unsorted => ' · books in no tab',
                                    _ => '',
                                  },
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: T.bodyS.copyWith(color: c.text2),
                            ),
                          ],
                        ),
                      ),
                      IconBtn(A4Icons.pencil, 'Rename ${t.name}', () async {
                        final name = await askText(context, 'Rename tab', text: t.name);
                        if (name == null || name.isEmpty) return;
                        t.name = name;
                        lib.saveTabs();
                      }),
                      const SizedBox(width: 12),
                      IconBtn(A4Icons.trash2, 'Delete ${t.name}', () {
                        final at = lib.tabs.indexOf(t);
                        lib.removeTab(t);
                        showNote(
                          'Deleted the tab ${t.name}. Its books are still here',
                          action: 'Undo',
                          onAction: () {
                            lib.tabs.insert(at, t);
                            lib.saveTabs();
                          },
                        );
                      }),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                A4Button(
                  'Add tab',
                  () async {
                    final name = await askText(context, 'New tab', hint: 'Name', yes: 'Add');
                    if (name != null && name.isNotEmpty) lib.addTab(name);
                  },
                  icon: A4Icons.plus,
                  look: Look.tonal,
                ),
                A4Button('Restore default tabs', () {
                  lib.restoreTabs();
                  showNote('All, Unsorted, Reading and Listening are back');
                }, look: Look.text),
              ],
            ),
          ),
          const Rule(),
          A4Row(
            'Sort new books for me',
            icon: A4Icons.folderInput,
            sub: 'Audiobooks go to Listening, and other books to Reading once you open them',
            on: app.settings.sortImports,
            onTap: () => app.settings.set('sortImports', !app.settings.sortImports),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Text(
              'Deleting a tab never deletes books. Books in no tab still appear in All, and Restore default tabs brings All, Unsorted, Reading and Listening back.',
              style: T.bodyS.copyWith(color: c.text3),
            ),
          ),
        ],
      );
    },
  );
}
