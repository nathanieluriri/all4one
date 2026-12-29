import 'dart:async';
import 'dart:math';


import '../data/fmt.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// One place where some words stand. [P] says where that is.
class Hit<P> {
  const Hit(this.place, this.before, this.match, this.after, this.where);
  final P place;
  final String before, match, after, where;
}

/// Words that are looked for, and every place found so far. The search goes on
/// after its list is closed, so a quick Enter doesn't end it.
class Found<P> extends ChangeNotifier {
  Found(this.words, {this.most = 500});
  final String words;
  final int most;
  final hits = <Hit<P>>[];

  /// The place that is shown, or -1 while there is none yet.
  int at = -1;
  bool busy = true, _over = false;

  bool get stop => _over || hits.length >= most;

  static RegExp pattern(String words) =>
      RegExp(RegExp.escape(words).replaceAll(RegExp("['’]"), "['’]").replaceAll(RegExp(r'\s+'), r'\s+'), caseSensitive: false, unicode: true);

  void look(String text, P Function(Match) place, String Function(Match) where) {
    String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
    for (final m in pattern(words).allMatches(text)) {
      if (stop) return;
      final (before, after) = around(text, m.start, m.end);
      hits.add(Hit(place(m), clean(before), clean(m[0]!), clean(after), where(m)));
    }
  }

  void more() {
    if (!_over) notifyListeners();
  }

  void done() {
    busy = false;
    more();
  }

  /// Picks the first place that is [ahead], or the very first one once
  /// everything was looked through. True when that just happened.
  bool settle(bool Function(P) ahead) {
    if (at >= 0) return false;
    final i = hits.indexWhere((h) => ahead(h.place));
    if (i < 0 && (busy || hits.isEmpty)) return false;
    at = max(0, i);
    return true;
  }

  @override
  void dispose() {
    _over = true;
    super.dispose();
  }
}

/// The words, how many places there are, and a way from one to the next.
class FoundBar extends StatelessWidget {
  const FoundBar(this.found, {super.key, required this.onStep, required this.onDone});
  final Found<Object?> found;
  final ValueChanged<int> onStep;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    void step(int by) => found.at < 0 ? null : onStep(by);
    return Container(
      constraints: BoxConstraints(maxWidth: min(420, MediaQuery.sizeOf(context).width - 24)),
      decoration: BoxDecoration(
        color: c.surface2,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: c.lineStrong.withValues(alpha: .6)),
      ),
      padding: const EdgeInsets.only(left: 18),
      child: ListenableBuilder(
        listenable: found,
        builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(found.words, maxLines: 1, overflow: TextOverflow.ellipsis, style: T.labelL.copyWith(color: c.text))),
          const SizedBox(width: 10),
          Text(found.at < 0 ? 'Searching' : '${found.at + 1} of ${found.hits.length}${found.busy ? '+' : ''}', style: T.labelM.copyWith(color: c.text2)),
          RotatedBox(quarterTurns: 2, child: IconBtn(A4Icons.chevronDown, 'The one before', () => step(-1), size: 20)),
          IconBtn(A4Icons.chevronDown, 'The next one', () => step(1), size: 20),
          IconBtn(A4Icons.x, 'Done', onDone, size: 20),
        ]),
      ),
    );
  }
}

/// A box to type words in, and every place that has them. [idle] stands there
/// while nothing is typed. Closes its sheet with the [Found] when a place is
/// picked, or on Enter.
class FindPanel<P> extends StatefulWidget {
  const FindPanel({super.key, required this.hint, required this.none, required this.search, required this.ahead, required this.idle, this.focus = false, this.shrink = false});
  final String hint, none;
  final Future<void> Function(Found<P> found) search;
  final bool Function(P) ahead;
  final List<Widget> idle;
  final bool focus, shrink;
  @override
  State<FindPanel<P>> createState() => _FindPanelState<P>();
}

class _FindPanelState<P> extends State<FindPanel<P>> {
  final _query = TextEditingController();
  Timer? _wait;
  Found<P>? _found;

  @override
  void dispose() {
    _wait?.cancel();
    _drop();
    _query.dispose();
    super.dispose();
  }

  void _drop() {
    _found?.dispose();
    _found = null;
  }

  void _more() => setState(() {});

  void _start() {
    _wait?.cancel();
    final q = _query.text.trim();
    if (q == _found?.words) return;
    setState(_drop);
    if (q.length < 2) return;
    final f = _found = Found<P>(q)..addListener(_more);
    unawaited(widget.search(f).then((_) {}, onError: (Object _) {}).whenComplete(f.done));
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 250), _start);
    setState(() {});
  }

  void _open([int at = -1]) {
    _start();
    final f = _found;
    if (f == null || !f.busy && f.hits.isEmpty) return;
    f.at = at;
    f
      ..settle(widget.ahead)
      ..removeListener(_more);
    _found = null;
    Navigator.pop(context, f);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c, q = _query.text.trim(), f = _found, hits = f?.hits ?? <Hit<P>>[], busy = f == null || f.busy || f.words != q;
    return Column(mainAxisSize: widget.shrink ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
              autofocus: widget.focus,
              cursorColor: c.accent,
              style: T.bodyL.copyWith(color: c.text),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _open(),
              onChanged: _typed,
              decoration: InputDecoration.collapsed(hintText: widget.hint, hintStyle: T.bodyL.copyWith(color: c.text3)),
            ),
          ),
          if (q.isNotEmpty)
            IconBtn(A4Icons.x, 'Clear', () {
              _query.clear();
              _start();
            }, size: 18, box: 40),
        ]),
      ),
      if (q.length < 2)
        ...widget.idle
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Text(
            busy ? 'Searching. ${hits.length} so far' : hits.isEmpty ? 'Nothing found for “$q”${widget.none}' : hits.length >= f.most ? 'First ${f.most} places' : many(hits.length, 'place'),
            style: T.labelM.copyWith(color: c.text3),
          ),
        ),
        Flexible(
          fit: widget.shrink ? FlexFit.loose : FlexFit.tight,
          child: ListView.builder(
            shrinkWrap: widget.shrink,
            padding: EdgeInsets.zero,
            itemCount: hits.length,
            itemBuilder: (context, i) {
              final h = hits[i];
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
          ),
        ),
      ],
    ]);
  }
}
