import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/lang.dart';
import '../data/settings.dart';
import 'control.dart';
import 'controls.dart';
import 'data.dart';
import 'haptics.dart';
import 'signs.dart';
import 'stage.dart';
import 'words.dart';

/// The five families, and the look without any.
enum Style {
  manga,
  cartoon,
  pixel,
  cockpit,
  soap,
  plain;

  String get title => t('motion.family.$name');
  String get line => t('motion.family.${name}Line');
  static const families = [manga, cartoon, pixel, cockpit, soap];
}

/// How lively. [size] and [count] scale all that is thrown; without [loud] only dust, ticks and lines are left.
enum Strength {
  calm(.62, .5, false),
  normal(.84, .75, true),
  wild(1, 1, true);

  const Strength(this.size, this.count, this.loud);
  String get title => t('motion.strength.$name');
  String get line => t('motion.strength.${name}Line');
  final double size, count;
  final bool loud;
}

/// Every place in the app that can wear a control: its name and where it is for the settings, the controls that fit,
/// the usual one first, and what a skin is given there.
enum Place {
  button(['manga.button'], ButtonData),
  toggle(['manga.toggle', 'cartoon.toggle', 'cockpit.mode'], ToggleData),
  check(['manga.checkbox', 'cartoon.checkbox'], CheckData),
  pick(['manga.radio', 'cartoon.radio'], ChoiceData),
  slide(['manga.slider', 'soap.slider'], AmountData),
  field(['manga.input', 'cartoon.input', 'cockpit.input'], FieldData),
  segments(['manga.segmented', 'cockpit.tabs'], ChoiceData),
  tabs(['manga.tabs', 'cartoon.tabs', 'cockpit.tabs'], ChoiceData),
  menu(['manga.select', 'soap.menu'], MenuData),
  readerMenu(['soap.menu', 'manga.popover'], MenuData),
  lookup(['manga.popover'], MenuData),
  shortWait(['pixel.sigil', 'manga.progress'], ProgressData),
  dialog(['manga.dialog'], DialogData),
  note(['manga.toast', 'cartoon.toast'], NoteData),
  notes(['manga.notify-stack', 'soap.notifications'], NotesData),
  tip(['cartoon.tooltip', 'manga.tooltip'], TipData),
  progress(['manga.progress', 'cartoon.progress'], ProgressData),
  fold(['manga.accordion'], FoldData),
  sort(['manga.sortable'], SortData),
  step(['manga.stepper', 'cockpit.stepper'], AmountData),
  copy(['manga.copy'], ButtonData),
  write(['manga.composer'], FieldData),
  find(['manga.command', 'cockpit.tabs'], FindData),
  pin(['manga.otp'], PinData),
  pinNew(['pixel.keep', 'manga.otp'], PinData),
  unlock(['cockpit.lock'], UnlockData),
  drop(['manga.dropzone'], DropData),
  add(['soap.fab', 'manga.button'], AddData),
  shelves(['soap.tags', 'manga.checkbox'], TagsData),
  import(['pixel.round', 'manga.progress'], ProgressData),
  packs(['cockpit.loading', 'manga.progress', 'pixel.round'], ProgressData),
  setUp(['cockpit.checklist'], StepsData),
  speechWait(['manga.reel', 'cockpit.loading', 'pixel.round'], ProgressData),
  narrator(['cockpit.agent', 'manga.agent-status'], WorkData),
  matching(['pixel.sage', 'manga.agent-status'], WorkData),
  speed(['manga.dial', 'cockpit.dial'], AmountData),
  sleep(['soap.dial', 'cockpit.stepper'], AmountData),
  volume(['cartoon.slider', 'cockpit.dial', 'soap.slider'], AmountData),
  warmth(['soap.slider', 'manga.slider'], AmountData),
  dayNight(['cartoon.toggle', 'manga.toggle'], ToggleData),
  focus(['cockpit.mode', 'manga.toggle'], ToggleData),
  pull(['soap.pull-refresh', 'manga.pull-refresh'], PullData),
  rate(['cartoon.rating', 'manga.star-rating', 'manga.rating'], RateData),
  finished(['cartoon.checkbox', 'manga.checkbox'], CheckData),
  surprise(['cartoon.button', 'manga.button'], ButtonData),
  next(['manga.swipe-deck'], DeckData),
  delete(['pixel.hoard', 'manga.hold-button'], HoldData),
  holdReset(['soap.hold-button', 'manga.hold-button'], HoldData),
  sendOff(['pixel.raven', 'cockpit.launch'], HoldData),
  bigReset(['cockpit.launch', 'manga.hold-button'], HoldData),
  storage(['cartoon.progress', 'manga.progress'], ProgressData),
  alarm(['cockpit.alert'], AlarmData),
  deviceName(['cockpit.input', 'manga.input'], FieldData);

  const Place(this.fits, this.data);
  String get title => t('motion.place.$name');
  String get where => t('motion.place.${name}Where');
  final List<String> fits;
  final Type data;

  /// What it wears as long as nobody chose anything.
  String get usual => const MotionLook().at(this)?.id ?? none;

  /// Plain is always possible, except where the app has nothing plain to show.
  static const none = 'plain';
}

/// What the reader chose, worked out.
@immutable
class MotionLook {
  const MotionLook({this.on = true, this.strength = Strength.normal, this.off = const {}, this.places = const {}, this.reduced = false, this.haptics = true, this.words = 'en'});

  /// [device] says whether the device asks for less motion.
  MotionLook.from(Settings s, {bool device = false})
      : on = s.motion,
        strength = s.motionStrength,
        off = s.motionOff,
        places = s.motionPlaces,
        reduced = s.motionReduce && device,
        haptics = s.haptics,
        words = s.soundWords ?? s.lang;

  static const plain = MotionLook(on: false);

  final bool on, reduced, haptics;
  final Strength strength;
  final Set<Style> off;
  final Map<Place, String> places;

  /// Language of the sound words.
  final String words;

  /// The control that a place wears now, or null for the plain look.
  Control? at(Place p) {
    if (!on) return null;
    final want = places[p] ?? p.fits.first;
    if (want == Place.none) return null;
    Control? wear(String id) => switch (controls[id]) { final c? when c.takes(p.data) && !off.contains(c.style) => c, _ => null };
    final c = p.fits.contains(want) ? controls[want] : null;
    // A family that is off is replaced by Manga; one that is not built yet by the usual control first.
    return wear(want) ?? (c != null && off.contains(c.style) ? null : wear(p.fits.first)) ?? p.fits.where((id) => id.startsWith('manga.')).map(wear).nonNulls.firstOrNull;
  }

  /// Small touches that have no control of their own, like the squash of a row, belong to Manga.
  bool get taps => on && !off.contains(Style.manga);

  MotionLook copy({bool? on, Strength? strength, Map<Place, String>? places, Set<Style>? off, bool? reduced, String? words}) => MotionLook(
        on: on ?? this.on,
        strength: strength ?? this.strength,
        off: off ?? this.off,
        places: places ?? this.places,
        reduced: reduced ?? this.reduced,
        haptics: haptics,
        words: words ?? this.words,
      );

  @override
  bool operator ==(Object other) =>
      other is MotionLook && other.on == on && other.reduced == reduced && other.haptics == haptics && other.strength == strength && other.words == words && setEquals(other.off, off) && mapEquals(other.places, places);
  @override
  int get hashCode => Object.hash(on, reduced, haptics, strength, words, Object.hashAllUnordered(off), places.length);
}

/// Hands the look to everything below. Without one, all is plain.
class Motion extends InheritedWidget {
  const Motion({super.key, required this.look, required super.child});
  final MotionLook look;

  static MotionLook of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Motion>()?.look ?? MotionLook.plain;

  /// The same without being built again when it changes, for what happens on a tap.
  static MotionLook read(BuildContext context) => context.getInheritedWidgetOfExactType<Motion>()?.look ?? MotionLook.plain;

  @override
  bool updateShouldNotify(Motion old) => old.look != look;
}

/// What is tried out in the gallery, over the settings of the reader, until it is closed.
final trial = ValueNotifier<({Strength? strength, String? words})>((strength: null, words: null));

/// Reads the settings for the whole app and has the right words ready.
class MotionScope extends StatelessWidget {
  const MotionScope({super.key, required this.settings, required this.child});
  final Settings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([settings, trial]),
        builder: (context, child) {
          final look = MotionLook.from(settings, device: MediaQuery.disableAnimationsOf(context)).copy(strength: trial.value.strength, words: trial.value.words);
          if (look.on) Words.use(look.words);
          Signs.code = settings.lang;
          Haptic.on = look.haptics;
          stage
            ..half = settings.raw('motionHalf') == true
            ..onSlow = () => settings.note('motionHalf', true);
          return Motion(look: look, child: child!);
        },
        child: child,
      );
}

/// Shows [data] as the control that [place] wears now, or [plain] when there is none.
class Placed<D extends Object> extends StatelessWidget {
  const Placed(this.place, this.data, {super.key, required this.plain});
  final Place place;
  final D data;
  final Widget Function(BuildContext context, D data) plain;

  @override
  Widget build(BuildContext context) => Motion.of(context).at(place)?.wear(data) ?? plain(context, data);
}
