import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart';

import '../data/fmt.dart';
import '../data/lang.dart';
import '../motion/data.dart' show FieldData, FindData;
import '../motion/style.dart' show Motion;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// One place where some words stand. [P] says where that is.
class Hit<P> {
  const Hit(this.place, this.before, this.match, this.after, this.where);
  final P place;
  final String before, match, after;
  final String Function() where;
}

/// Words that are looked for, and every place found so far. The search goes on
/// after its list is closed, so a quick Enter doesn't end it.
class Found<P> extends ChangeNotifier {
  Found(this.words, {this.most = 500});
  final String words;
  final int most;
  final hits = <Hit<P>>[];

  /// The place that is shown.
  int at = 0;

  /// [hollow] when some pages hold no text at all.
  bool busy = true, hollow = false, _over = false;

  bool get stop => _over || hits.length >= most;

  static RegExp pattern(String words) =>
      RegExp(RegExp.escape(words).replaceAll(RegExp("['’]"), "['’]").replaceAll(RegExp(r'\s+'), r'\s+'), caseSensitive: false, unicode: true);

  void look(String text, P Function(Match) place, String Function(Match) where) {
    String clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ');
    for (final m in pattern(words).allMatches(text)) {
      if (stop) return;
      final (before, after) = around(text, m.start, m.end);
      hits.add(Hit(place(m), clean(before), clean(m[0]!), clean(after), () => where(m)));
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
  /// everything was looked through. False while that can't be told.
  bool settle(bool Function(P) ahead) {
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
  const FoundBar(this.found, {super.key, required this.onStep, required this.onDone, this.onListen});
  final Found<Object?> found;
  final ValueChanged<int> onStep;
  final VoidCallback onDone;
  final VoidCallback? onListen;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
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
          Text(t(found.busy ? 'found.ofMore' : 'found.of', {'n': found.at + 1, 'all': found.hits.length}), style: T.labelM.copyWith(color: c.text2)),
          RotatedBox(quarterTurns: 2, child: IconBtn(A4Icons.chevronDown, t('found.before'), () => onStep(-1), size: 20, box: 40)),
          IconBtn(A4Icons.chevronDown, t('found.next'), () => onStep(1), size: 20, box: 40),
          if (onListen != null) IconBtn(A4Icons.play, t('found.listen'), onListen, size: 20, box: 40, color: c.listenText),
          IconBtn(A4Icons.x, t('common.done'), onDone, size: 20, box: 40),
        ]),
      ),
    );
  }
}

/// A box to type words in, and every place that has them. [idle] stands there
/// while nothing is typed. Closes its sheet with the [Found] when a place is
/// picked, or on Enter.
class FindPanel<P> extends StatefulWidget {
  const FindPanel({super.key, required this.hint, required this.search, required this.ahead, required this.idle, this.focus = false, this.shrink = false});
  final String hint;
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
  final _focus = FocusNode();
  Found<P>? _found;

  /// Enter was pressed, so the first place that turns up is opened.
  bool _enter = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _wait?.cancel();
    _drop();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _drop() {
    _found?.dispose();
    _found = null;
  }

  bool _key(KeyEvent e) {
    final k = HardwareKeyboard.instance;
    if (e is! KeyDownEvent || e.logicalKey != LogicalKeyboardKey.keyF || !k.isControlPressed && !k.isMetaPressed || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    _focus.requestFocus();
    return true;
  }

  void _more() {
    if (_enter && _found!.settle(widget.ahead)) return _close();
    setState(() {});
  }

  void _start() {
    _wait?.cancel();
    final q = _query.text.trim();
    if (q == _found?.words) return;
    setState(_drop);
    _enter = false;
    if (q.length < 2) return;
    final f = _found = Found<P>(q)..addListener(_more);
    unawaited(widget.search(f).then((_) {}, onError: (Object _) {}).whenComplete(f.done));
  }

  void _typed(String _) {
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 250), _start);
    setState(() {});
  }

  void _first() {
    _start();
    if (_found == null) return;
    _enter = true;
    _more();
  }

  void _close() {
    final f = _found!..removeListener(_more);
    _found = null;
    Navigator.pop(context, f);
  }

  void _pick(int i) {
    _found!.at = i;
    _close();
  }

  static Option _option(Hit<Object?> h) => Option('${h.before}${h.match}${h.after}', sub: h.where(), mark: (h.before.length, h.before.length + h.match.length));

  /// The line that says how much was found.
  String _count(String q, Found<P>? f, List<Hit<P>> hits, {required bool busy}) =>
      busy ? t('found.busy', {'n': hits.length}) : hits.isEmpty ? t(f!.hollow ? 'found.nothingScanned' : 'found.nothing', {'words': q}) : hits.length >= f!.most ? t('found.first', {'n': f.most}) : t('found.places', {'n': hits.length});

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim(), f = _found, hits = f?.hits ?? <Hit<P>>[], busy = f == null || f.busy || f.words != q, some = q.length > 1;
    final find = Placed(
      Place.find,
      FindData(
        FieldData(_query, hint: widget.hint, label: widget.hint, focus: _focus, auto: widget.focus, onChanged: _typed, onSubmit: (_) => _first()),
        some ? _options(hits) : const [],
        busy ? -1 : hits.indexWhere((h) => widget.ahead(h.place)),
        _pick,
        busy: some && busy,
        note: some ? _count(q, f, hits, busy: busy) : null,
      ),
      plain: _plain,
    );
    // The card has a shadow and a frame of its own.
    if (Motion.of(context).at(Place.find) == null) return find;
    return Column(mainAxisSize: widget.shrink ? MainAxisSize.min : MainAxisSize.max, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(flex: some ? 1 : 0, child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 20, 12), child: find)),
      if (!some) ...widget.idle,
    ]);
  }

  var _all = <Option>[];
  Object? _allOf;

  /// The same list while nothing new was found, and only the new ones otherwise.
  List<Option> _options(List<Hit<P>> hits) {
    if (!identical(_allOf, _found)) _all = [];
    _allOf = _found;
    return _all.length == hits.length ? _all : _all = [..._all, ...hits.skip(_all.length).map(_option)];
  }

  Widget _plain(BuildContext context, FindData _) {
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
              focusNode: _focus,
              autofocus: widget.focus,
              cursorColor: c.accent,
              style: T.bodyL.copyWith(color: c.text),
              textInputAction: TextInputAction.search,
              onSubmitted: (_) {
                _focus.requestFocus();
                _first();
              },
              onChanged: _typed,
              decoration: InputDecoration.collapsed(hintText: widget.hint, hintStyle: T.bodyL.copyWith(color: c.text3)),
            ),
          ),
          if (q.isNotEmpty)
            IconBtn(A4Icons.x, t('common.clear'), () {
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
            _count(q, f, hits, busy: busy),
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
                onTap: () => _pick(i),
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
                    Text(h.where(), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: c.text3)),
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
