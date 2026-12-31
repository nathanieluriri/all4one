import 'dart:math';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart' show FoldData;
import '../reader/document.dart';
import '../reader/piece.dart';
import '../theme/tokens.dart';
import 'found.dart';
import 'marks_sheet.dart';
import 'widgets.dart';

/// Contents and search. A panel on the left in wide windows, a sheet on phones.
/// Gives a place, or the places that were found.
Future<Object?> openContents(BuildContext context, Document doc, Item item, {required int s, required int o, bool search = false}) {
  final panel = ContentsPanel(doc: doc, item: item, s: s, o: o, search: search);
  if (MediaQuery.sizeOf(context).width < Gap.wide) return openSheet<Object>(context, (_) => panel, tall: true);
  final c = context.c;
  return showGeneralDialog<Object>(
    context: context,
    barrierDismissible: true,
    barrierLabel: t('reader.closeContents'),
    barrierColor: Colors.black.withValues(alpha: .4),
    transitionDuration: const Duration(milliseconds: 200),
    transitionBuilder: (_, a, _, child) =>
        SlideTransition(position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerLeft,
      child: A4Theme(
        colors: c,
        child: Material(color: c.surface, child: SafeArea(child: SizedBox(width: 380, height: double.infinity, child: Padding(padding: const EdgeInsets.only(top: 16), child: OverKeyboard(child: panel))))),
      ),
    ),
  );
}

class ContentsPanel extends StatefulWidget {
  const ContentsPanel({super.key, required this.doc, required this.item, required this.s, required this.o, this.search = false});
  final Document doc;
  final Item item;
  final int s, o;
  final bool search;
  @override
  State<ContentsPanel> createState() => _ContentsPanelState();
}

class _ContentsPanelState extends State<ContentsPanel> {
  int _tab = 0;
  late final ScrollController _list;
  Document get d => widget.doc;

  @override
  void initState() {
    super.initState();
    var at = 0;
    for (final (i, c) in d.all.indexed) {
      if (c.a < widget.s || (c.a == widget.s && c.b <= widget.o)) at = i;
    }
    // A long book with parts shows one part at a time.
    final heads = [for (final (i, c) in d.all.indexed) if (_level(c) == 0 && i + 1 < d.all.length && _level(d.all[i + 1]) > 0) i];
    if (heads.length > 1 && d.all.length > 16) {
      for (var i = 0; i < d.all.length; i++) {
        final to = heads.contains(i) ? d.all.indexWhere((c) => _level(c) == 0, i + 1) : i + 1;
        _parts.add((i, to < 0 ? d.all.length : to));
        i = _parts.last.$2 - 1;
      }
      _open.addAll([for (final (i, (a, z)) in _parts.indexed) if (z - a > 1 && at >= a && at < z) i]);
    }
    final part = _parts.indexWhere((p) => at >= p.$1 && at < p.$2);
    _list = ScrollController(initialScrollOffset: max(0, (part < 0 ? at * 48.0 : part * 62 + (at - _parts[part].$1) * 48.0) - 140));
  }

  /// The rows from one to another that belong together under the first of them, or one row alone. Empty for a flat list.
  final _parts = <(int, int)>[];
  final _open = <int>{};
  static int _level(Chapter c) => c.depth < 0 ? -1 - c.depth : c.depth;

  @override
  void dispose() {
    _list.dispose();
    super.dispose();
  }

  Future<void> _find(Found<Run> f) async {
    final d = this.d;
    for (var s = 0; s < d.sections && !f.stop; s++) {
      for (final b in (await d.doc(s)).blocks) {
        f.look(b.text, (m) => Run(s, b.start + m.start, b.start + m.end), (m) {
          final o = b.start + m.start, ch = d.chapters.isEmpty ? '' : chapterName(d.chapters[d.chapterAt(s, o)].title, 0);
          return '${ch.isEmpty ? '' : '$ch · '}${percent(d.progress(s, o))}';
        });
      }
      if (s % 3 == 0) {
        f.more();
        await Future<void>.delayed(Duration.zero);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s, o = widget.o;
    return FindPanel<Run>(
      hint: t('reader.searchBook'),
      focus: widget.search,
      shrink: true,
      search: _find,
      ahead: (r) => r.section > s || r.section == s && r.from >= o,
      idle: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Seg({0: t('reader.contents'), 1: t('reader.saved')}, _tab, (v) => setState(() => _tab = v)),
        ),
        Flexible(
          child: _tab == 1
                ? MarksSheet(widget.item, bare: true, onGo: (s) {
                    final p = s.place;
                    if (p['s'] != null) Navigator.pop(context, Run(p['s'] as int, p['o'] as int, p['e'] as int? ?? p['o'] as int));
                  })
                : ListView.builder(
                    shrinkWrap: true,
                    controller: _list,
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: _parts.isEmpty ? d.all.length : _parts.length,
                    itemBuilder: (context, i) => _parts.isEmpty ? _row(context, i) : _part(context, i),
                  ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, int i) {
    final c = context.c, ch = d.all[i], group = ch.depth < 0, depth = _level(ch);
    final on = !group && d.chapters.isNotEmpty && identical(ch, d.chapters[d.chapterAt(widget.s, widget.o)]);
    return Tap(
      onTap: () => Navigator.pop(context, Run(ch.a, ch.b, ch.b)),
      selected: on,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.0 + depth * 16, 8, 20, 8),
          child: Row(children: [
            Expanded(child: Text(chapterName(ch.title, i), style: (group ? T.titleS : T.bodyL).copyWith(color: on ? c.accent : group ? c.text2 : c.text))),
            const SizedBox(width: 12),
            Text(percent(d.progress(ch.a, ch.b)), style: T.bodyS.copyWith(color: c.text3)),
          ]),
        ),
      ),
    );
  }

  Widget _part(BuildContext context, int n) {
    final (a, z) = _parts[n];
    if (z - a == 1) return _row(context, a);
    Widget rows(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = a; i < z; i++) _row(context, i)]);
    return Padding(
      key: ValueKey(n),
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Placed(
        Place.fold,
        FoldData(chapterName(d.all[a].title, a), sub: t('common.chapters', {'n': z - a - 1}), open: _open.contains(n), onTap: () => setState(() => _open.contains(n) ? _open.remove(n) : _open.add(n)), child: rows(context)),
        plain: (context, _) => rows(context),
      ),
    );
  }
}
