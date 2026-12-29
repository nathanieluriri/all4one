import 'dart:async';

import '../data/lang.dart';
import '../motion/data.dart';
import '../motion/style.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

/// Something that can't be taken back: a card with what goes and what stays, and a control that has to be held. Without
/// animations it is the question it always was.
Future<void> holdTo(BuildContext context, Place place, {required String title, required String body, required String label, required String yes, required String done, required VoidCallback run, bool danger = true}) async {
  final look = Motion.read(context);
  if (look.at(place) == null) {
    if (!await confirm(context, title: title, body: body, yes: yes, danger: danger)) return;
    run();
    return showNote(done);
  }
  // It keeps what it wears while the settings that say so may go.
  final gone = await openCard<bool>(context, (_) => Motion(look: look, child: _HoldCard(place, title, body, label, done, run)));
  if (gone ?? false) showNote(done);
}

class _HoldCard extends StatefulWidget {
  const _HoldCard(this.place, this.title, this.body, this.label, this.done, this.run);
  final Place place;
  final String title, body, label, done;
  final VoidCallback run;
  @override
  State<_HoldCard> createState() => _HoldCardState();
}

class _HoldCardState extends State<_HoldCard> {
  bool _done = false;
  Timer? _end;

  void _run() {
    if (_done) return;
    widget.run();
    setState(() => _done = true);
    final long = Motion.read(context).reduced ? 1200 : (Motion.read(context).at(widget.place)?.name == 'launch' ? 3300 : 1500);
    _end = Timer(Duration(milliseconds: long), () => mounted ? Navigator.pop(context, true) : null);
  }

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(header: true, child: Text(widget.title, style: T.titleL.copyWith(color: context.c.text))),
        const SizedBox(height: 8),
        Text(widget.body, style: T.bodyM.copyWith(color: context.c.text2)),
        const SizedBox(height: 26),
        Center(child: Placed(widget.place, HoldData(widget.label, _run, done: widget.done), plain: (_, _) => const SizedBox())),
        const SizedBox(height: 14),
        Center(child: A4Button(t(_done ? 'common.done' : 'common.cancel'), () => Navigator.pop(context, _done), look: Look.text)),
      ]);
}
