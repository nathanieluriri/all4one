import 'dart:async';
import 'dart:math';

import '../data/fmt.dart';
import '../data/models.dart';
import '../reader/document.dart';
import '../reader/piece.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'marks_sheet.dart';
import 'widgets.dart';

/// Places where some words were found, and the one that was tapped.
class FoundRuns {
  FoundRuns(this.words, this.runs, this.at);
  final String words;
  final List<Run> runs;
  int at;
}

/// Contents and search. A panel on the left in wide windows, a sheet on phones.
/// Gives a place, or the places that were found.
Future<Object?> openContents(BuildContext context, Document doc, Item item, {required int s, required int o, bool search = false}) {
  final panel = ContentsPanel(doc: doc, item: item, s: s, o: o, search: search);
  if (MediaQuery.sizeOf(context).width < Gap.wide) return openSheet<Object>(context, (_) => panel, tall: true);
  final c = context.c;
  return showGeneralDialog<Object>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close the contents',
    barrierColor: Colors.black.withValues(alpha: .4),
    transitionDuration: const Duration(milliseconds: 200),
    transitionBuilder: (_, a, _, child) =>
        SlideTransition(position: Tween(begin: const Offset(-1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
    pageBuilder: (context, _, _) => Align(
      alignment: Alignment.centerLeft,
      child: A4Theme(
        colors: c,
        child: Material(color: c.surface, child: SafeArea(child: SizedBox(width: 380, height: double.infinity, child: Padding(padding: const EdgeInsets.only(top: 16), child: panel)))),
      ),
    ),
  );
}

class _Hit {
  _Hit(this.run, this.before, this.match, this.after, this.where);
  final Run run;
  final String before, match, after, where;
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
  final _query = TextEditingController();
  final _hits = <_Hit>[];
  int _job = 0, _tab = 0;
  bool _searching = false;
  Timer? _wait;
  late final ScrollController _list;
  Document get d => widget.doc;

  @override
  void initState() {
    super.initState();
    var at = 0;
    for (final (i, c) in d.all.indexed) {
      if (c.a < widget.s || (c.a == widget.s && c.b <= widget.o)) at = i;
    }
    _list = ScrollController(initialScrollOffset: max(0, at * 48.0 - 140));
  }

  @override
  void dispose() {
    _job++;
    _wait?.cancel();
    _query.dispose();
    _list.dispose();
    super.dispose();
  }

  void _open(int i) => Navigator.pop(context, FoundRuns(_query.text.trim(), [for (final h in _hits) h.run], i));

  void _typed(String q) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 250), () => _find(q.trim()));
    setState(() {});
  }

  Future<void> _find(String q) async {
    final job = ++_job;
    setState(() {
      _hits.clear();
      _searching = q.length > 1;
    });
    if (q.length < 2) return;
    final want = RegExp(RegExp.escape(q).replaceAll(RegExp(r"['’]"), "['’]").replaceAll(RegExp(r'\s+'), r'\s+'), caseSensitive: false, unicode: true);
    for (var s = 0; s < d.sections && _hits.length < 500; s++) {
      final doc = await d.doc(s);
      if (job != _job || !mounted) return;
      for (final b in doc.blocks) {
        for (final m in want.allMatches(b.text)) {
          final (before, after) = around(b.text, m.start, m.end);
          final ch = d.chapters.isEmpty ? '' : chapterName(d.chapters[d.chapterAt(s, b.start + m.start)].title, 0);
          _hits.add(_Hit(Run(s, b.start + m.start, b.start + m.end), before, m[0]!, after,
              '${ch.isEmpty ? '' : '$ch · '}${percent(d.progress(s, b.start + m.start))}'));
        }
      }
      if (s % 3 == 0) {
        setState(() {});
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (job == _job && mounted) setState(() => _searching = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, q = _query.text.trim();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        padding: const EdgeInsets.only(left: 14, right: 4),
        height: 48,
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          A4Icon2(A4Icons.search, c.text2, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _query,
              autofocus: widget.search,
              cursorColor: c.accent,
              style: T.bodyL.copyWith(color: c.text),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                if (_hits.isNotEmpty) _open(max(0, _hits.indexWhere((h) => h.run.section > widget.s || h.run.section == widget.s && h.run.from >= widget.o)));
              },
              onChanged: _typed,
              decoration: InputDecoration.collapsed(hintText: 'Search in this book', hintStyle: T.bodyL.copyWith(color: c.text3)),
            ),
          ),
          if (q.isNotEmpty)
            IconBtn(A4Icons.x, 'Clear', () {
              _query.clear();
              _typed('');
            }, size: 18, box: 40),
        ]),
      ),
      if (q.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(_searching ? 'Searching. ${_hits.length} so far' : _hits.isEmpty ? 'Nothing found for “$q”' : '${_hits.length >= 500 ? 'First 500 places' : many(_hits.length, 'place')}',
              style: T.labelM.copyWith(color: c.text3)),
        )
      else
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Seg(const {0: 'Contents', 1: 'Saved'}, _tab, (v) => setState(() => _tab = v)),
        ),
      Flexible(
        child: q.length > 1
            ? ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: _hits.length,
                itemBuilder: (context, i) {
                  final h = _hits[i];
                  return Tap(
                    onTap: () => _open(i),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text.rich(
                          TextSpan(style: T.bodyM.copyWith(color: c.text2), children: [
                            TextSpan(text: h.before),
                            TextSpan(text: h.match, style: TextStyle(color: c.accent, fontWeight: FontWeight.w700)),
                            TextSpan(text: h.after),
                          ]),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(h.where, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: c.text3)),
                      ]),
                    ),
                  );
                },
              )
            : _tab == 1
                ? MarksSheet(widget.item, bare: true, onGo: (s) {
                    final p = s.place;
                    if (p['s'] != null) Navigator.pop(context, Run(p['s'] as int, p['o'] as int, p['e'] as int? ?? p['o'] as int));
                  })
                : ListView.builder(
                    shrinkWrap: true,
                    controller: _list,
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: d.all.length,
                    itemBuilder: (context, i) {
                      final ch = d.all[i], group = ch.depth < 0, depth = group ? -1 - ch.depth : ch.depth;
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
                    },
                  ),
      ),
    ]);
  }
}
