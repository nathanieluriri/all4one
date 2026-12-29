import 'dart:io';

import '../data/fmt.dart';
import '../data/importer.dart';
import '../data/lang.dart';
import '../data/models.dart';
import '../data/open_library.dart';
import '../platform/files.dart';
import '../theme/icon.dart';
import '../theme/icons.g.dart';
import '../theme/tokens.dart';
import 'app.dart';
import 'covers.dart';
import 'widgets.dart';

Future<bool> deleteBooks(BuildContext context, List<Item> items) async {
  final ok = await confirm(
    context,
    title: items.length == 1 ? t('item.delete.title', {'title': items.first.title}) : t('item.delete.titleMany', {'n': items.length}),
    body: t('item.delete.body', {'n': items.length}),
    yes: t('common.delete'),
    danger: true,
  );
  if (!ok) return false;
  if (app.sound.value case final s? when items.any((i) => i.id == s.item?.id || i.pair == s.item?.id)) await s.close();
  await app.lib.remove([
    for (final i in items) ...[i.id, ?i.pair],
  ]);
  showNote(t('item.deleted', {'n': items.length}));
  return true;
}

/// Lets the user pick the other half of a pair from the library or from files.
Future<bool> linkOther(BuildContext context, Item item) async {
  final wantAudio = !item.isAudio;
  final all = app.lib.everything.where((i) => i.pair == null && (wantAudio ? i.isAudio : i.kind == Kind.ebook)).toList()
    ..sort((a, b) {
      final x = Importer.sameWork(a, item) ? 0 : 1, y = Importer.sameWork(b, item) ? 0 : 1;
      return x != y ? x - y : a.title.compareTo(b.title);
    });
  final pick = await openSheet<Object>(
    context,
    (context) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(
          t(wantAudio ? 'item.link.audiobook' : 'item.linkEbook'),
          sub: t(wantAudio ? 'item.link.audiobook.body' : 'item.link.ebook.body'),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              for (final i in all)
                Tap(
                  onTap: () => Navigator.pop(context, i),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Row(
                      children: [
                        Cover(i, width: 36),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                i.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.titleS.copyWith(color: context.c.text),
                              ),
                              Text(
                                '${i.author}${i.author.isEmpty ? '' : ' · '}${i.badge}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: T.bodyS.copyWith(color: context.c.text2),
                              ),
                            ],
                          ),
                        ),
                        if (Importer.sameWork(i, item)) Text(t('item.link.sameTitle'), style: T.labelM.copyWith(color: context.c.accent)),
                      ],
                    ),
                  ),
                ),
              A4Row(t(wantAudio ? 'item.link.pickAudiobook' : 'item.link.pickEbook'), icon: A4Icons.plus, onTap: () => Navigator.pop(context, 'file')),
            ],
          ),
        ),
      ],
    ),
  );
  Item? other = pick is Item ? pick : null;
  if (pick == 'file') {
    final paths = await Files.pickBooks(audio: wantAudio, text: !wantAudio);
    if (paths.isEmpty) return false;
    final r = await app.importer.add(paths, move: Files.copies);
    if (item.pair != null) return true;
    other = [...r.added, ...r.already].where((i) => wantAudio ? i.isAudio : i.kind == Kind.ebook).firstOrNull;
    if (other == null) {
      showNote(r.failed.isEmpty ? t(wantAudio ? 'item.link.notAudiobook' : 'item.link.notEbook') : r.failed.first.$2);
      return false;
    }
  }
  if (other == null) return false;
  item.isAudio ? app.lib.link(other, item) : app.lib.link(item, other);
  app.player.reloadPairing();
  showNote(t('item.linked'));
  return true;
}

enum _Detail { title, author, year, series, language, tags, description }

class _FieldState {
  _FieldState(this.what, this.mine, this.found) : text = TextEditingController(text: found ?? mine ?? ''), use = found != null;
  final _Detail what;
  String get name => t('item.field.${what.name}');
  final String? mine, found;
  final TextEditingController text;
  bool use, editing = false;
  bool get offer => found != null;
  bool get touched => offer ? use : text.text.trim() != (mine ?? '');
}

/// "Edit details", with or without what Open Library knows.
class EditDetails extends StatefulWidget {
  const EditDetails(this.item, {super.key, this.found});
  final Item item;
  final Found? found;
  @override
  State<EditDetails> createState() => _EditDetailsState();
}

class _EditDetailsState extends State<EditDetails> {
  late final List<_FieldState> fields;
  String? _picture;
  bool _useCover = false;

  @override
  void initState() {
    super.initState();
    final i = widget.item, f = widget.found;
    String? news(String? mine, String? found) => f == null || found == null || found.isEmpty || (mine ?? '').isNotEmpty ? null : found;
    fields = [
      _FieldState(_Detail.title, i.title, null),
      _FieldState(_Detail.author, i.author, news(i.author, f?.author)),
      _FieldState(_Detail.year, i.year?.toString(), news(i.year?.toString(), f?.year?.toString())),
      _FieldState(_Detail.series, i.series == null ? null : [i.series!, if (i.seriesNo != null) _no(i.seriesNo!)].join(' #'), news(i.series, f?.series)),
      _FieldState(_Detail.language, languageName(i.language), news(languageName(i.language), languageName(f?.language))),
      _FieldState(_Detail.tags, i.tags.isEmpty ? null : i.tags.join(', '), news(i.tags.join(), f?.tags.join(', '))),
      _FieldState(_Detail.description, i.description, news(i.description, f?.description)),
    ];
    _useCover = f?.coverId != null && i.cover == null;
  }

  static String _no(double n) => n == n.roundToDouble() ? '${n.round()}' : '$n';
  int get _count => fields.where((f) => f.touched).length + (_picture != null || _useCover ? 1 : 0);

  Future<void> _apply() async {
    final i = widget.item;
    _FieldState field(_Detail d) => fields.firstWhere((f) => f.what == d);
    String? at(_Detail d) {
      final f = field(d);
      final v = f.offer ? (f.use ? f.text.text : f.mine) : f.text.text;
      return v == null || v.trim().isEmpty ? null : v.trim();
    }

    final lang = at(_Detail.language), series = at(_Detail.series), cut = RegExp(r'^(.*?)\s*#\s*([\d.]+)$').firstMatch(series ?? '');
    i
      ..title = at(_Detail.title) ?? i.title
      ..author = at(_Detail.author) ?? ''
      ..year = int.tryParse(at(_Detail.year) ?? '')
      ..series = cut == null ? series : cut[1]
      ..seriesNo = cut == null ? i.seriesNo : double.tryParse(cut[2]!)
      ..language = !field(_Detail.language).touched ? i.language : lang == null ? null : languageId(lang)
      ..tags = [
        for (final tag in (at(_Detail.tags) ?? '').split(RegExp('[,、，]')))
          if (tag.trim().isNotEmpty) tag.trim(),
      ]
      ..description = at(_Detail.description);
    if (series == null) i.seriesNo = null;
    app.lib.save(i);
    Navigator.pop(context);
    try {
      if (_picture != null) {
        await Importer.setCover(app.lib, i, await File(_picture!).readAsBytes());
      } else if (_useCover) {
        await Importer.setCover(app.lib, i, await fetchCover(widget.found!.coverId!));
      }
    } on Object {
      showNote(t('item.edit.coverFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(t('item.edit'), style: T.titleL.copyWith(color: c.text)),
              ),
              A4Button(widget.found == null ? t('common.save') : t('item.edit.apply', {'n': _count}), _count == 0 ? null : _apply),
            ],
          ),
        ),
        if (widget.found != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                A4Icon2(A4Icons.globe, c.text2, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(t('item.edit.found'), style: T.bodyS.copyWith(color: c.text2)),
                ),
              ],
            ),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            children: [
              for (final f in fields) ...[f.offer ? _offer(c, f) : _plain(f), const SizedBox(height: 16)],
              _cover(c),
            ],
          ),
        ),
      ],
    );
  }

  Widget _plain(_FieldState f) => Field(
    controller: f.text,
    label: f.name,
    hint: t(switch (f.what) { _Detail.series => 'item.edit.none', _Detail.tags => 'item.edit.tagsHint', _ => 'item.edit.unknown' }),
    lines: f.what == _Detail.description ? 8 : 1,
    number: f.what == _Detail.year,
    onChanged: (_) => setState(() {}),
  );

  Widget _offer(A4Colors c, _FieldState f) {
    final long = f.what == _Detail.description;
    final old = f.mine == null || f.mine!.isEmpty ? t(long ? 'item.edit.noDescription' : 'item.edit.unknown') : f.mine!;
    final before = Text(
      old,
      style: T.bodyM.copyWith(color: c.text3, decoration: f.use ? TextDecoration.lineThrough : null, decorationColor: c.text3),
    );
    final after = Text(
      f.found!,
      maxLines: long ? 8 : 2,
      overflow: TextOverflow.ellipsis,
      style: T.bodyL.copyWith(color: f.use ? c.text : c.text3),
    );
    return Tap(
      radius: 12,
      onTap: () => setState(() => f.use = !f.use),
      selected: f.use,
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(f.name, style: T.labelM.copyWith(color: c.text3)),
                  const SizedBox(height: 4),
                  if (long) ...[
                    before,
                    const SizedBox(height: 4),
                    after,
                  ] else
                    Row(
                      children: [
                        before,
                        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: A4Icon2(A4Icons.arrowLeft, c.text3, size: 16).flipped),
                        Expanded(child: after),
                      ],
                    ),
                ],
              ),
            ),
            if (f.use) A4Icon2(A4Icons.checkCheck, c.accent, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _cover(A4Colors c) => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
    decoration: BoxDecoration(color: c.surface2, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('item.field.cover'), style: T.labelM.copyWith(color: c.text3)),
        const SizedBox(height: 10),
        Row(
          children: [
            if (_picture != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.file(File(_picture!), width: 48, height: 72, fit: BoxFit.cover),
              )
            else
              Cover(widget.item, width: 48),
            const SizedBox(width: 14),
            Expanded(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  A4Chip(
                    t('item.edit.pickPicture'),
                    on: _picture != null,
                    onTap: () async {
                      final p = await Files.pickPicture();
                      if (p == null) return;
                      setState(() {
                        _picture = p;
                        _useCover = false;
                      });
                    },
                  ),
                  if (widget.found?.coverId != null)
                    A4Chip(
                      t('item.edit.foundCover'),
                      on: _useCover,
                      onTap: () => setState(() {
                        _picture = null;
                        _useCover = !_useCover;
                      }),
                    ),
                  if (widget.item.cover != null)
                    A4Chip(
                      t('item.edit.drawnCover'),
                      onTap: () {
                        widget.item.cover = null;
                        app.lib.save(widget.item);
                        setState(() {});
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

extension on Widget {
  Widget get flipped => Transform.flip(flipX: true, child: this);
}

/// Reading buddy, share and other menus use this row of icons.
typedef Choice = (String label, IconPaths icon, VoidCallback go);
