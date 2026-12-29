import 'dart:async';

import '../audio/say_like.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../motion/data.dart' show FieldData;
import '../motion/fx.dart' show FxRole;
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'samples.dart';
import 'widgets.dart';

SayLike get _ways => SayLike(app.settings);

void _put(String word, String? how, Item? book) {
  _ways.set(word, how, book: book);
  if (book != null) app.lib.store.putItem(book);
  app.narrator.speech.resaid();
}

/// Lets the voice say [text], or says why it can't.
Future<void> _hear(String id, String text) async {
  final v = app.narrator.voice ?? await app.narrator.pickVoice();
  if (v == null) return showNote(t('say.noVoice'));
  if (!await Samples.play(id, () => app.narrator.speech.taste(v, text))) showNote(t('voice.silent'));
}

/// The reader writes how [word] sounds, hears it, and keeps it. True when something changed.
Future<bool> sayLikeThis(BuildContext context, String word, {Item? book}) async {
  final done = await openSheet<bool>(context, (_) => _SaySheet(SayLike.plain(word), book), tall: true);
  unawaited(Samples.stop());
  return done ?? false;
}

class _SaySheet extends StatefulWidget {
  const _SaySheet(this.word, this.book);
  final String word;
  final Item? book;
  @override
  State<_SaySheet> createState() => _SaySheetState();
}

class _SaySheetState extends State<_SaySheet> {
  late final String? _here = widget.book == null ? null : SayLike.look(SayLike.inBook(widget.book!), widget.word), _had = _here ?? SayLike.look(_ways.everywhere, widget.word);
  late final _how = TextEditingController(text: _had);
  late bool _every = widget.book == null || _here == null && _had != null;

  @override
  void dispose() {
    _how.dispose();
    super.dispose();
  }

  void _keep() {
    final how = _how.text.trim(), book = widget.book;
    if (how.isEmpty) return _forget();
    // The one that was there for this book would win over the new one.
    if (_every && _here != null) _put(widget.word, null, book);
    _put(widget.word, how, _every ? null : book);
    Navigator.pop(context, true);
    showNote(t('say.kept', {'word': widget.word}));
  }

  void _forget() {
    if (_had == null) return Navigator.pop(context, false);
    _put(widget.word, null, _here == null ? null : widget.book);
    Navigator.pop(context, true);
    showNote(t('say.forgotten', {'word': widget.word}));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: Listenable.merge([_how, Samples.now]),
      builder: (context, _) {
        final how = _how.text.trim(), on = Samples.now.value == 'say', low = MediaQuery.sizeOf(context).height < 480, gap = SizedBox(height: low ? 10 : 16);
        final hear = A4Button(t(on ? 'common.stop' : how.isEmpty ? 'say.hearNow' : 'say.hear'), () => _hear('say', how.isEmpty ? widget.word : how), icon: on ? A4Icons.pause : A4Icons.play, look: Look.listenTonal, expand: true);
        final keep = A4Button(t('say.keep'), how.isEmpty ? null : _keep, look: Look.listen, expand: true);
        return ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
          Text(t('say.title'), style: T.titleL.copyWith(color: c.text)),
          if (!low) ...[const SizedBox(height: 4), Text(t('say.sub'), style: T.bodyM.copyWith(color: c.text2)), gap],
          Text(widget.word, maxLines: 2, overflow: TextOverflow.ellipsis, style: T.headline.copyWith(color: c.listenText)),
          SizedBox(height: low ? 6 : 12),
          Placed(
            Place.field,
            FieldData(_how, label: t('say.sounds'), hint: t('say.hint'), auto: true, onSubmit: (_) => _hear('say', how.isEmpty ? widget.word : how), role: FxRole.listen),
            plain: (context, d) => Field(controller: _how, label: d.label, hint: d.hint, auto: true, onSubmit: d.onSubmit),
          ),
          if (!low) ...[gap, hear],
          if (widget.book != null) ...[gap, Seg({false: t('say.thisBook'), true: t('say.allBooks')}, _every, (v) => setState(() => _every = v), listen: true)],
          gap,
          if (low) Row(children: [Expanded(flex: 3, child: hear), const SizedBox(width: 8), Expanded(flex: 2, child: keep)]) else keep,
          const SizedBox(height: 4),
          A4Button(t(_had == null ? 'common.notNow' : 'say.forget'), _forget, look: Look.text, expand: true),
        ]);
      },
    );
  }
}

/// Every word that is said in the reader's own way: hear it, change it or let it go.
class SaidWords extends StatelessWidget {
  const SaidWords({super.key});

  static List<(String word, String how, Item? book)> get all => [
        for (final e in _ways.everywhere.entries) (e.key, e.value, null),
        for (final i in app.lib.everything)
          for (final e in SayLike.inBook(i).entries) (e.key, e.value, i),
      ]..sort((a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([app.settings, app.narrator.speech, app.lib, Samples.now]),
        builder: (context, _) {
          final list = all, c = context.c;
          return ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 12), children: [
            SheetTitle(t('say.list'), sub: list.isEmpty ? null : t('say.listSub')),
            if (list.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), child: Text(t('say.none'), style: T.bodyM.copyWith(color: c.text2))),
            for (final (word, how, book) in list)
              Tap(
                onTap: () => sayLikeThis(context, word, book: book),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$word  ·  $how', style: T.bodyL.copyWith(color: c.text)),
                        Text(book?.title ?? t('say.allBooks'), maxLines: 1, overflow: TextOverflow.ellipsis, style: T.bodyS.copyWith(color: c.text2)),
                      ]),
                    ),
                    IconBtn(Samples.now.value == 'say:$word' ? A4Icons.pause : A4Icons.play, t('say.hearWord', {'word': word}), () => _hear('say:$word', how), size: 20, color: c.listenText),
                    IconBtn(A4Icons.trash2, t('say.remove', {'word': word}), () {
                      _put(word, null, book);
                      if (book != null) app.lib.save(book);
                      showNote(t('say.forgotten', {'word': word}), action: t('common.undo'), onAction: () {
                        _put(word, how, book);
                        if (book != null) app.lib.save(book);
                      });
                    }, size: 20),
                  ]),
                ),
              ),
          ]);
        },
      );
}
