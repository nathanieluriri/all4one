import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/icon.dart';
import '../theme/tokens.dart';
import 'fx.dart';

/// What controls are given. A skin gets nothing else, so any style can stand in for another at the same place. A null
/// callback means that it can't be used now. `label` without a visible text is for screen readers.

enum Look { filled, tonal, listen, listenTonal, outline, text, danger }

class MenuItem {
  const MenuItem(this.label, this.icon, this.onTap, {this.danger = false});
  final String label;
  final IconPaths icon;
  final VoidCallback onTap;
  final bool danger;
}

/// For [Look]: the colours of what it throws, and whether it gets the full effect.
extension LookRole on Look {
  FxRole get role => switch (this) { Look.listen || Look.listenTonal => FxRole.listen, Look.danger => FxRole.danger, _ => FxRole.read };
  bool get loud => this == Look.filled || this == Look.listen;
}

/// [done] stands on it for a moment afterwards, like "Copied".
class ButtonData {
  const ButtonData(this.label, this.onTap, {this.icon, this.look = Look.filled, this.expand = false, this.done});
  final String label;
  final String? done;
  final VoidCallback? onTap;
  final IconPaths? icon;
  final Look look;
  final bool expand;

  /// Its fill, if it has one, and the colour of its words.
  (Color?, Color) paint(A4Colors c) {
    if (onTap == null) return (look == Look.text || look == Look.danger || look == Look.outline ? null : c.surface3, c.text3);
    return switch (look) {
      Look.filled => (c.accent, c.onAccent),
      Look.tonal => (c.accentBox, c.onAccentBox),
      Look.listen => (c.listen, A4Colors.night.inverse),
      Look.listenTonal => (c.listenBox, c.onListenBox),
      Look.outline => (null, c.text),
      Look.text => (null, c.accent),
      Look.danger => (null, c.error),
    };
  }

  double get left => look == Look.text || look == Look.danger ? 12 : (icon == null ? 24 : 20);
  double get right => look == Look.text || look == Look.danger ? 12 : 24;
}

/// Without [onChanged] it stands in a row that is tapped as a whole; it then only shows [on].
class ToggleData {
  const ToggleData(this.on, {this.onChanged, this.label, this.role = FxRole.read});
  final bool on;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final FxRole role;
}

/// [dim]: it is on already and can't be changed here. Without [onChanged] it stands in a row like [ToggleData].
class CheckData {
  const CheckData(this.on, {this.onChanged, this.label, this.dim = false, this.role = FxRole.read});
  final bool on, dim;
  final ValueChanged<bool>? onChanged;
  final String? label;
  final FxRole role;
}

/// [mark] is the part of [label] that was looked for, from and to which letter.
class Option {
  const Option(this.label, {this.sub, this.icon, this.count, this.mark});
  final String label;
  final String? sub;
  final IconPaths? icon;
  final int? count;
  final (int, int)? mark;
}

/// One of several: rows, segments, tabs. [along] is the place between two tabs while a finger swipes the pages.
class ChoiceData {
  const ChoiceData(this.options, this.index, this.onPick, {this.along, this.role = FxRole.read});
  final List<Option> options;
  final int index;
  final ValueChanged<int> onPick;
  final Animation<double>? along;
  final FxRole role;
}

/// Any number of several.
class TagsData {
  const TagsData(this.options, this.picked, this.onTap, {this.role = FxRole.read});
  final List<Option> options;
  final Set<int> picked;
  final ValueChanged<int> onTap;
  final FxRole role;
}

/// A number between two others: sliders, dials, steppers. [onEnd] hears where the hand let go, [say] puts it in words.
/// [usual] is where most people leave it, for a mark. With [loop] the first comes after the last, as on a clock.
/// [onAsk]: the number itself was tapped, to type another one.
class AmountData {
  const AmountData(this.value, {required this.min, required this.max, required this.onChanged, this.onEnd, this.steps, this.label, this.say, this.usual, this.loop = false, this.onAsk, this.role = FxRole.read});
  final double value, min, max;
  final double? usual;
  final bool loop;
  final VoidCallback? onAsk;
  final ValueChanged<double>? onChanged, onEnd;
  final int? steps;
  final String? label;
  final String Function(double)? say;
  final FxRole role;

  double get part => max == min ? 0 : ((value - min) / (max - min)).clamp(0.0, 1.0);
  double get step => (max - min) / (steps ?? 20);
  double at(double part) {
    var t = part.clamp(0.0, 1.0);
    if (steps != null) t = (t * steps!).round() / steps!;
    return min + t * (max - min);
  }

  /// The value [by] steps on from [from], always on a whole step.
  double next(int by, [double? from]) {
    final n = steps ?? 20, i = (((from ?? value) - min) / step).round() + by;
    return max == min ? min : min + (loop ? i % (n + 1) : i.clamp(0, n)) * step;
  }

  String tell(double v) => say?.call(v) ?? '${max == min ? 0 : ((v - min) / (max - min) * 100).round()}%';

  void nudge(int by) {
    final v = (value + by * step).clamp(min, max);
    onChanged?.call(v);
    onEnd?.call(v);
  }
}

class FieldData {
  const FieldData(this.controller, {this.label, this.hint, this.lines = 1, this.onSubmit, this.onChanged, this.auto = false, this.secret = false, this.number = false, this.focus, this.role = FxRole.read});
  final TextEditingController controller;
  final String? label, hint;
  final int lines;
  final ValueChanged<String>? onSubmit, onChanged;
  final bool auto, secret, number;
  final FocusNode? focus;
  final FxRole role;
}

/// A field and what it found. [note] is the line that says how much that is. [child] stands there in place of [options]:
/// a grid of books, or what is shown while nothing is typed.
class FindData {
  const FindData(this.field, this.options, this.index, this.onPick, {this.busy = false, this.note, this.child});
  final FieldData field;
  final List<Option> options;
  final int index;
  final ValueChanged<int> onPick;
  final bool busy;
  final String? note;
  final Widget? child;
}

/// Something small that opens where [from] is, in the coordinates of the app: a menu of [items], or any [child].
/// [close] takes it away; [leaving] turns true then, and the control has [Control.leave] seconds to go.
class MenuData {
  const MenuData({this.items = const [], this.child, required this.from, required this.leaving, required this.onPick, required this.close, this.role = FxRole.read});
  final List<MenuItem> items;
  final Widget? child;
  final Rect from;
  final ValueListenable<bool> leaving;
  final ValueChanged<MenuItem> onPick;
  final VoidCallback close;
  final FxRole role;
}

/// A card over the page. [child] has its padding and its buttons already.
class DialogData {
  const DialogData(this.child, {required this.leaving, this.width = 340, this.role = FxRole.read});
  final Widget child;
  final double width;
  final ValueListenable<bool> leaving;
  final FxRole role;
}

class NoteData {
  const NoteData(this.text, {this.action, this.onAction, required this.leaving, required this.close, this.role = FxRole.read});
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final ValueListenable<bool> leaving;
  final VoidCallback close;
  final FxRole role;
}

class NotesData {
  const NotesData(this.notes, {this.onClear, this.clear});
  final List<NoteData> notes;
  final VoidCallback? onClear;
  final String? clear;
}

/// A hint about what is at [from].
class TipData {
  const TipData(this.text, {required this.from, required this.leaving});
  final String text;
  final Rect from;
  final ValueListenable<bool> leaving;
}

/// [value] from 0 to 1, or null when nobody knows. [note] is shown with it where there is room, [done] at the end.
/// [height] is that of the bar; a cloud, a tag or a hero may stand out of the box above and below it.
class ProgressData {
  const ProgressData(this.value, {this.label, this.note, this.done, this.height = 8, this.failed = false, this.role = FxRole.listen});
  final double? value;
  final String? label, note, done;
  final double height;
  final bool failed;
  final FxRole role;
}

/// What a control at [Place.speechWait] is given. The place asks for no more than [ProgressData], so anything that shows
/// a part can stand there; what can do more looks for this. It fills the box it gets, which is [height] high.
class WaitData extends ProgressData {
  const WaitData(super.value, {this.ready = 0, this.goal = 600, this.rate, this.made = 0, this.coming = const [], this.buddy, this.over = false, this.small = false, this.open, this.home, super.label, super.height = 152, super.failed}) : super(role: FxRole.listen);

  /// Seconds of speech: what there is, what is waited for, and what is made in a second when that is known.
  final double ready, goal;
  final double? rate;

  /// How many sentences were made ever, and the next ones.
  final int made;
  final List<String> coming;

  /// The name of the reader's buddy, or null when it is off.
  final String? buddy;

  /// The wait has ended well. The control has [Control.leave] seconds for its finish, or .7 when [small]: the reader was
  /// in a hurry, or it was only a short wait.
  final bool over, small;

  /// 1 while the panel is open. On the way to 0 it folds, and [home] is where the small reel of the bar is, in the box.
  final Animation<double>? open;
  final Offset? home;
}

class StepsData {
  const StepsData(this.steps, this.done, {this.failed = false, this.role = FxRole.read});
  final List<String> steps;

  /// How many are behind us. The next one is under way.
  final int done;
  final bool failed;
  final FxRole role;
}

class FoldData {
  const FoldData(this.title, {required this.open, required this.onTap, required this.child, this.sub, this.role = FxRole.read});
  final String title;
  final String? sub;
  final bool open;
  final VoidCallback onTap;
  final Widget child;
  final FxRole role;
}

/// [onMove]: take the row at [from] out and put it in at [to], counted without it. [height] is that of a row, with the
/// reader's text size in it.
class SortData {
  const SortData(this.rows, this.onMove, {this.height = 64, this.role = FxRole.read});
  final FxRole role;
  final List<({Object id, String label, Widget child})> rows;
  final void Function(int from, int to) onMove;
  final double height;
}

enum PinState { typing, wrong, right }

/// [value] is what was typed so far, [length] how many digits are wanted (or the least number, for a new one). With
/// [secret] digits are hidden. [PinState.wrong] clears it: [onChanged] is asked for an empty value if it isn't empty yet.
class PinData {
  const PinData(this.value, {this.length = 4, this.state = PinState.typing, required this.onChanged, this.onSubmit, this.label, this.auto = false, this.secret = true});
  final String value;
  final int length;
  final PinState state;
  final ValueChanged<String> onChanged;
  final VoidCallback? onSubmit;
  final String? label;
  final bool auto, secret;
}

class UnlockData {
  const UnlockData({required this.open, required this.onOpened});
  final bool open;
  final VoidCallback onOpened;
}

/// Files over the window ([over]) and those that were let go. [onGone] is told when [names] were seen and may be forgotten.
class DropData {
  const DropData({required this.over, this.names = const [], this.label = '', this.onGone});
  final bool over;
  final List<String> names;
  final String label;
  final VoidCallback? onGone;
}

class AddData {
  const AddData(this.label, this.items);
  final String label;
  final List<MenuItem> items;
}

enum Work { idle, thinking, searching, reading, writing, asking, done, failed }

/// [onTap] is for work that asks something or has failed.
class WorkData {
  const WorkData(this.work, this.label, {this.part, this.onTap, this.role = FxRole.listen});
  final Work work;
  final String label;
  final double? part;
  final VoidCallback? onTap;
  final FxRole role;
}

class RateData {
  const RateData(this.stars, this.onPick, {this.label, this.role = FxRole.read});
  final int stars;
  final ValueChanged<int>? onPick;
  final String? label;
  final FxRole role;
}

/// Cards from the top down. [onThrow] hears which one went and whether it went to the right; a tap on the top card is
/// the same as throwing it to the right. The list stays as it is meanwhile: the deck goes on by itself, or lies at [top]
/// if that is given. [end] lies under the last card.
class DeckData {
  const DeckData(this.count, this.card, this.onThrow, {this.left, this.right, this.size = const Size(220, 300), this.top, this.end, this.role = FxRole.read});
  final int count;
  final int? top;
  final Widget? end;
  final FxRole role;
  final Widget Function(BuildContext context, int index) card;
  final void Function(int index, bool right) onThrow;
  final String? left, right;
  final Size size;
}

/// Something serious: held for [seconds] until it happens, or only tapped when that is 0. [items] are what goes.
class HoldData {
  const HoldData(this.label, this.onDone, {this.seconds = 1.2, this.icon, this.items = const [], this.done, this.work = Work.idle, this.role = FxRole.danger});
  final String label;
  final VoidCallback? onDone;
  final double seconds;
  final IconPaths? icon;
  final List<String> items;
  final String? done;
  final Work work;
  final FxRole role;
}

/// How far the page is pulled down, 1 where it lets go, and whether it is busy since. The page is then [pull] times [room]
/// lower than usual, and the control lies over the gap: under the bar, over the page, not taking any touch.
class PullData {
  const PullData(this.pull, {this.busy = false, this.done = false, this.label, this.room = 84, this.role = FxRole.read});
  final double pull, room;
  final FxRole role;
  final bool busy, done;
  final String? label;
}

class AlarmData {
  const AlarmData(this.title, this.body, {this.action, this.onAction, required this.close, this.role = FxRole.danger});
  final String title, body;
  final String? action;
  final VoidCallback? onAction;
  final VoidCallback close;
  final FxRole role;
}
