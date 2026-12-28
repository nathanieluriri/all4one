import 'dart:io';

import '../data/fmt.dart';
import '../data/importer.dart';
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
  final n = many(items.length, 'book');
  final ok = await confirm(
    context,
    title: items.length == 1 ? 'Delete ${items.first.title}?' : 'Delete $n?',
    body:
        'The copy in this app goes, with its highlights and bookmarks. Your original ${items.length == 1 ? 'file stays' : 'files stay'} where ${items.length == 1 ? 'it was' : 'they were'}.',
    yes: 'Delete',
    danger: true,
  );
  if (!ok) return false;
  if (app.sound.value case final s? when items.any((i) => i.id == s.item?.id || i.pair == s.item?.id)) await s.close();
  await app.lib.remove([
    for (final i in items) ...[i.id, ?i.pair],
  ]);
  showNote('Deleted $n');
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
          wantAudio ? 'Link the audiobook' : 'Link the ebook',
          sub: wantAudio ? 'Reading and listening then share one place.' : 'Its text is matched to the audio on this device.',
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
                        if (Importer.sameWork(i, item)) Text('Same title', style: T.labelM.copyWith(color: context.c.accent)),
                      ],
                    ),
                  ),
                ),
              A4Row(wantAudio ? 'Pick an audiobook file' : 'Pick an ebook file', icon: A4Icons.plus, onTap: () => Navigator.pop(context, 'file')),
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
      showNote(r.failed.isEmpty ? 'That isn\'t ${wantAudio ? 'an audiobook' : 'an ebook'}' : r.failed.first.$2);
      return false;
    }
  }
  if (other == null) return false;
  item.isAudio ? app.lib.link(other, item) : app.lib.link(item, other);
  app.player.reloadPairing();
  showNote('Linked. Reading and listening now share one place');
  return true;
}

class _FieldState {
  _FieldState(this.name, this.mine, this.found) : text = TextEditingController(text: found ?? mine ?? ''), use = found != null;
  final String name;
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
      _FieldState('Title', i.title, null),
      _FieldState('Author', i.author, news(i.author, f?.author)),
      _FieldState('Year', i.year?.toString(), news(i.year?.toString(), f?.year?.toString())),
      _FieldState('Series', i.series == null ? null : [i.series!, if (i.seriesNo != null) _no(i.seriesNo!)].join(' #'), news(i.series, f?.series)),
      _FieldState('Language', languageName(i.language), news(languageName(i.language), f?.language)),
      _FieldState('Tags', i.tags.isEmpty ? null : i.tags.join(', '), news(i.tags.join(), f?.tags.join(', '))),
      _FieldState('Description', i.description, news(i.description, f?.description)),
    ];
    _useCover = f?.coverId != null && i.cover == null;
  }

  static String _no(double n) => n == n.roundToDouble() ? '${n.round()}' : '$n';
  int get _count => fields.where((f) => f.touched).length + (_picture != null || _useCover ? 1 : 0);

  Future<void> _apply() async {
    final i = widget.item;
    String? at(String n) {
      final f = fields.firstWhere((f) => f.name == n);
      final v = f.offer ? (f.use ? f.text.text : f.mine) : f.text.text;
      return v == null || v.trim().isEmpty ? null : v.trim();
    }

    final series = at('Series'), cut = RegExp(r'^(.*?)\s*#\s*([\d.]+)$').firstMatch(series ?? '');
    i
      ..title = at('Title') ?? i.title
      ..author = at('Author') ?? ''
      ..year = int.tryParse(at('Year') ?? '')
      ..series = cut == null ? series : cut[1]
      ..seriesNo = cut == null ? i.seriesNo : double.tryParse(cut[2]!)
      ..language = at('Language')
      ..tags = [
        for (final t in (at('Tags') ?? '').split(','))
          if (t.trim().isNotEmpty) t.trim(),
      ]
      ..description = at('Description');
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
      showNote('The details are saved, but the cover couldn\'t be loaded');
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
                child: Text('Edit details', style: T.titleL.copyWith(color: c.text)),
              ),
              A4Button(widget.found == null ? 'Save' : 'Apply $_count', _count == 0 ? null : _apply),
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
                  child: Text('Found on Open Library · tap a field to keep yours', style: T.bodyS.copyWith(color: c.text2)),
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
    hint: f.name == 'Series'
        ? 'None'
        : f.name == 'Tags'
        ? 'Separate tags with commas'
        : 'Unknown',
    lines: f.name == 'Description' ? 8 : 1,
    number: f.name == 'Year',
    onChanged: (_) => setState(() {}),
  );

  Widget _offer(A4Colors c, _FieldState f) {
    final long = f.name == 'Description';
    final old = f.mine == null || f.mine!.isEmpty ? (long ? 'From the file: none' : 'Unknown') : f.mine!;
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
        Text('Cover', style: T.labelM.copyWith(color: c.text3)),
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
                    'Pick a picture',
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
                      'Use the one from Open Library',
                      on: _useCover,
                      onTap: () => setState(() {
                        _picture = null;
                        _useCover = !_useCover;
                      }),
                    ),
                  if (widget.item.cover != null)
                    A4Chip(
                      'Use a drawn cover',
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
