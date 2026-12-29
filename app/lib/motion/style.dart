import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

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
  manga('Manga', 'Bursts, smoke and loud words, drawn like an action comic'),
  cartoon('Cartoon', 'Gloves, birds and grumpy bulbs from the 1930s'),
  pixel('Pixel quests', 'Small stories with tiny heroes while you wait'),
  cockpit('Cockpit', 'Switches and screens of a powerful machine'),
  soap('Soap bubbles', 'Calm shimmering film that wobbles and pops'),
  plain('Plain', 'No drawing, just the control');

  const Style(this.title, this.line);
  final String title, line;
  static const families = [manga, cartoon, pixel, cockpit, soap];
}

/// How lively. [size] and [count] scale all that is thrown; without [loud] only dust, ticks and lines are left.
enum Strength {
  calm('Calm', 'Squash and small puffs, no words', .62, .5, false),
  normal('Normal', 'Every big button gets its moment', .84, .75, true),
  wild('Wild', 'As much as it can take', 1, 1, true);

  const Strength(this.title, this.line, this.size, this.count, this.loud);
  final String title, line;
  final double size, count;
  final bool loud;
}

/// Every place in the app that can wear a control: its name and where it is for the settings, the controls that fit,
/// the usual one first, and what a skin is given there.
enum Place {
  button('Buttons', 'Every filled, tonal and plain button', ['manga.button'], ButtonData),
  toggle('Switches', 'Settings that are on or off', ['manga.toggle', 'cartoon.toggle', 'cockpit.mode'], ToggleData),
  check('Check marks', 'Choosing books and tabs', ['manga.checkbox', 'cartoon.checkbox'], CheckData),
  pick('One of a list', 'Sheets where you pick one thing', ['manga.radio', 'cartoon.radio'], ChoiceData),
  slide('Sliders', 'Text size, margins, spacing', ['manga.slider', 'soap.slider'], AmountData),
  field('Text fields', 'Wherever you type', ['manga.input', 'cartoon.input', 'cockpit.input'], FieldData),
  segments('Two or three choices', 'Small choices side by side', ['manga.segmented', 'cockpit.tabs'], ChoiceData),
  tabs('Tabs', 'The bar at the bottom and the tabs of your library', ['manga.tabs', 'cartoon.tabs', 'cockpit.tabs'], ChoiceData),
  menu('Menus', 'Behind the three dots', ['manga.select', 'soap.menu'], MenuData),
  readerMenu('Quick menu', 'While you read', ['soap.menu', 'manga.popover'], MenuData),
  lookup('Word look-up', 'Meanings and footnotes', ['manga.popover'], MenuData),
  shortWait('Short waits', 'Look-ups and quick loads', ['pixel.sigil', 'manga.progress'], ProgressData),
  dialog('Questions', 'Dialogs and cards', ['manga.dialog'], DialogData),
  note('Short notes', 'The messages that come and go', ['manga.toast', 'cartoon.toast'], NoteData),
  notes('Several notes', 'What an import found', ['manga.notify-stack', 'soap.notifications'], NotesData),
  tip('Hints', 'Hover, hold, first times', ['cartoon.tooltip', 'manga.tooltip'], TipData),
  progress('Running bars', 'When something is being made', ['manga.progress', 'cartoon.progress'], ProgressData),
  fold('Folding lists', 'Chapters and long groups', ['manga.accordion'], FoldData),
  sort('Sorting', 'The order of your tabs', ['manga.sortable'], SortData),
  step('Plus and minus', 'Go to a page, reminder time', ['manga.stepper', 'cockpit.stepper'], AmountData),
  copy('Copy', 'A quote from a book', ['manga.copy'], ButtonData),
  write('Writing a note', 'Notes on your marks', ['manga.composer'], FieldData),
  find('Search', 'In the library and in a book', ['manga.command', 'cockpit.tabs'], FindData),
  pin('PIN', 'Opening the app lock', ['manga.otp'], PinData),
  pinNew('A new PIN', 'Choosing one', ['pixel.keep', 'manga.otp'], PinData),
  unlock('Unlocking', 'The lock opens', ['cockpit.lock'], UnlockData),
  drop('Dropped files', 'Files over the window', ['manga.dropzone'], DropData),
  add('Add books', 'The round button in the library', ['soap.fab', 'manga.button'], AddData),
  shelves('Tabs of a book', 'Tab names and filters', ['soap.tags', 'manga.checkbox'], TagsData),
  import('Big imports', 'More than ten books at once', ['pixel.round', 'manga.progress'], ProgressData),
  packs('Downloads', 'Voices and speech models', ['cockpit.loading', 'manga.progress', 'pixel.round'], ProgressData),
  setUp('Setting up', 'First sync, first voice', ['cockpit.checklist'], StepsData),
  speechWait('Getting speech ready', 'Before a book is read aloud', ['manga.reel', 'cockpit.loading', 'pixel.round'], ProgressData),
  narrator('The narrator', 'What the voice is doing', ['cockpit.agent', 'manga.agent-status'], WorkData),
  matching('Matching', 'Finding the words of an audiobook', ['pixel.sage', 'manga.agent-status'], WorkData),
  speed('Speed', 'How fast a book is read', ['manga.dial', 'cockpit.dial'], AmountData),
  sleep('Sleep timer', 'Minutes until it goes quiet', ['soap.dial', 'cockpit.stepper'], AmountData),
  volume('Louder', 'In the sound sheet', ['cartoon.slider', 'cockpit.dial', 'soap.slider'], AmountData),
  warmth('Light and warmth', 'Of comic pages', ['soap.slider', 'manga.slider'], AmountData),
  dayNight('Day and night', 'The lamp above the themes', ['cartoon.toggle', 'manga.toggle'], ToggleData),
  focus('Incognito', 'Reading without a trace', ['cockpit.mode', 'manga.toggle'], ToggleData),
  pull('Pull down', 'On the library', ['soap.pull-refresh', 'manga.pull-refresh'], PullData),
  rate('Stars', 'For a book you finished', ['cartoon.rating', 'manga.star-rating', 'manga.rating'], RateData),
  finished('Finished', 'Marking a book as read', ['cartoon.checkbox', 'manga.checkbox'], CheckData),
  surprise('Surprise me', 'Opens any unread book', ['cartoon.button', 'manga.button'], ButtonData),
  next('What next?', 'A deck of unread books', ['manga.swipe-deck'], DeckData),
  delete('Deleting many books', 'Hold until they are gone', ['pixel.hoard', 'manga.hold-button'], HoldData),
  holdReset('Clearing', 'History, or the place in a book', ['soap.hold-button', 'manga.hold-button'], HoldData),
  sendOff('Sending', 'Sync now, export, share', ['pixel.raven', 'cockpit.launch'], HoldData),
  bigReset('Starting over', 'Puts every setting back', ['cockpit.launch', 'manga.hold-button'], HoldData),
  storage('Space used', 'In the storage settings', ['cartoon.progress', 'manga.progress'], ProgressData),
  alarm('Warnings', 'Storage nearly full, a damaged file', ['cockpit.alert'], AlarmData),
  deviceName('Name of this device', 'For sync', ['cockpit.input', 'manga.input'], FieldData);

  const Place(this.title, this.where, this.fits, this.data);
  final String title, where;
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
