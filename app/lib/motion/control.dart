import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/lang.dart';
import 'fx.dart';
import 'style.dart';

/// How a control looks for one kind of data.
class Skin<D extends Object> {
  const Skin(this.build);
  final Widget Function(D data) build;
  Type get data => D;
  Widget? call(Object data) => data is D ? build(data) : null;
}

/// One of the 66: its family and name, the words it shouts, its skins, and the film that shows it off.
/// Without skins it is not built yet, and its places wear something else.
class Control {
  const Control(this.style, this.name, {this.words = const [], this.skins = const [], this.leave = 0, this.film});
  final Style style;
  final String name;
  final List<String> words;
  final List<Skin> skins;

  /// Seconds it stays after [Leaving] says that it is no longer wanted, to walk off.
  final double leave;
  final Film? film;

  String get id => '${style.name}.$name';
  String get title => t('motion.control.${name.replaceAllMapped(RegExp('-(.)'), (m) => m[1]!.toUpperCase())}');
  bool get ready => skins.isNotEmpty;
  bool takes(Type data) => skins.any((s) => s.data == data);
  Widget? wear(Object data) => skins.map((s) => s(data)).nonNulls.firstOrNull;
  Iterable<Place> get places => Place.values.where((p) => p.fits.contains(id));
}

/// What a control shows in its film and in the gallery. Its data reads from here and writes back here.
class Toy extends ChangeNotifier {
  Toy({this.role = FxRole.read});
  final FxRole role;
  final leaving = ValueNotifier(false);
  final text = TextEditingController();
  double _value = 0;
  bool _on = false;
  int _index = 0, _count = 0;

  double get value => _value;
  set value(double v) => _set(() => _value = v);
  bool get on => _on;
  set on(bool v) => _set(() => _on = v);
  int get index => _index;
  set index(int v) => _set(() => _index = v);

  /// For anything else, like how often it was pressed.
  int get count => _count;
  set count(int v) => _set(() => _count = v);
  bool _gone = false;
  void _set(VoidCallback f) {
    f();
    if (!_gone) notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    leaving.dispose();
    text.dispose();
    super.dispose();
  }
}

/// A finger. Points are parts of the control's own box: (0, 0) is its top left corner and (1, 1) its bottom right one.
abstract class Finger {
  Toy get toy;
  void down([double x = .5, double y = .5]);
  void move(double x, double y);
  void up();
  void type(String text);

  /// The key that sends what was typed.
  void enter();
}

typedef Act = (double at, void Function(Finger f) run);

/// A tap that lies on it for a moment, like a real one.
List<Act> tap(double at, {double x = .5, double y = .5, double hold = .15}) => [(at, (f) => f.down(x, y)), (at + hold, (f) => f.up())];

/// Types [text] in [n] bits, one every .13 seconds, however long it is.
List<Act> typing(double at, int n, String Function() text) => [
      for (var i = 0; i < n; i++)
        (at + i * .13, (f) {
          final all = text().characters, from = all.length * i ~/ n;
          f.type('${all.skip(from).take(all.length * (i + 1) ~/ n - from)}');
        }),
    ];

/// A straight drag in steps of a sixtieth of a second.
List<Act> drag(double at, double seconds, (double, double) from, (double, double) to) {
  final n = (seconds * 60).ceil();
  return [
    (at, (f) => f.down(from.$1, from.$2)),
    for (var i = 1; i <= n; i++) (at + i / 60, (f) => f.move(from.$1 + (to.$1 - from.$1) * i / n, from.$2 + (to.$2 - from.$2) * i / n)),
    (at + (n + 1) / 60, (f) => f.up()),
  ];
}

/// Moves the toy's value on its own, as a download does.
List<Act> run(double at, double seconds, double from, double to) => [
      for (var i = 0; i <= seconds * 30; i++) (at + i / 30, (f) => f.toy.value = from + (to - from) * i / (seconds * 30)),
    ];

/// What happens at which second, and the moments worth a picture.
class Film {
  const Film(this.data, {this.acts = const [], this.shots = const [0, .15, .25, .35, .55, .95], this.size = const Size(240, 180), this.width, this.air = 14, this.most, this.start, this.pose, this.show});

  /// What the control is given, made again whenever the toy changes.
  final Object Function(Toy toy) data;
  final List<Act> acts;
  final List<double> shots;

  /// The picture, and how wide the control may be in it.
  final Size size;
  final double? width;

  /// How much room it needs over itself where it stands under words, in the settings, and how high it may get there when
  /// it would take all there is.
  final double air;
  final double? most;
  final void Function(Toy toy)? start;

  /// How it stands in the settings and the gallery until somebody touches it, like a bar that is half full.
  final void Function(Toy toy)? pose;

  /// For what opens over the page (a dialog, a menu, a note): builds the thing to press, which opens it with the
  /// app's own functions.
  final Widget Function(BuildContext context, Toy toy)? show;
}

/// Keeps its last child for [seconds] after it is taken away, and tells it so through [leaving].
class Leaving extends StatefulWidget {
  const Leaving({super.key, required this.seconds, required this.builder, required this.here});
  final double seconds;
  final bool here;
  final Widget Function(BuildContext context, ValueNotifier<bool> leaving) builder;
  @override
  State<Leaving> createState() => _LeavingState();
}

class _LeavingState extends State<Leaving> {
  var _going = ValueNotifier(false);
  Widget Function(BuildContext context, ValueNotifier<bool> leaving)? _last;
  Timer? _end;

  @override
  void initState() {
    super.initState();
    if (widget.here) _last = widget.builder;
  }

  @override
  void didUpdateWidget(Leaving old) {
    super.didUpdateWidget(old);
    if (widget.here) {
      _end?.cancel();
      if (_going.value) _going = ValueNotifier(false);
      _last = widget.builder;
    } else if (old.here) {
      if (widget.seconds == 0) {
        _last = null;
        return;
      }
      _going.value = true;
      _end = Timer(Duration(milliseconds: (widget.seconds * 1000).round()), () => mounted ? setState(() => _last = null) : null);
    }
  }

  @override
  void dispose() {
    _end?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _last == null ? const SizedBox(width: double.infinity) : KeyedSubtree(key: ObjectKey(_going), child: _last!(context, _going));
}
