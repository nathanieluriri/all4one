import 'dart:io';

import 'package:flutter/foundation.dart';

import '../motion/style.dart';
import 'db.dart';

enum ThemePick { dark, light, black, system }

enum PageStyle { paged, scroll }

/// Everything the user can set, stored as plain key and value rows.
class Settings extends ChangeNotifier {
  Settings(this._store) : _v = _store.settings();
  final Store _store;
  final Map<String, Object?> _v;

  static final _desk = Platform.isLinux || Platform.isWindows;

  T _get<T>(String key, T or) {
    final v = _v[key];
    if (or is double && v is num) return v.toDouble() as T;
    return v is T ? v : or;
  }

  void set(String key, Object? value) {
    if (_v[key] == value) return;
    note(key, value);
    notifyListeners();
  }

  /// Remembers something that nothing on the screen depends on.
  void note(String key, Object? value) {
    if (_v[key] == value) return;
    value == null ? _v.remove(key) : _v[key] = value;
    _store.setSetting(key, value);
  }

  Object? raw(String key) => _v[key];

  static const _kept = {'deviceId', 'deviceName', 'tabsSeen', 'pinHash', 'pinLong', 'syncFolder', 'syncedAt', 'proPreview', 'lang', 'welcomed', 'welcomePage', 'newsSeen', 'lastVersion', 'motionHalf', 'voicesFrom', 'quickOffered', 'hearWish', 'hearNow', 'notesAsked', 'sayLike', 'going', 'quietTimes'};
  void reset() {
    for (final k in _v.keys.where((k) => !_kept.contains(k) && !k.startsWith('voiceSpeed.')).toList()) {
      _v.remove(k);
      _store.setSetting(k, null);
    }
    notifyListeners();
  }

  ThemePick get theme => ThemePick.values.byName(_get('theme', 'dark'));
  int get coverSize => _get('coverSize', 1);
  String get dateFormat => _get('dateFormat', 'd MMM y');
  bool get incognito => _get('incognito', false);
  bool get hideUnsortedTip => _get('hideUnsortedTip', false);
  bool get sortImports => _get('sortImports', true);
  String get librarySort => _get('librarySort', 'opened');
  Set<String> get libraryFilter => Set.of((_get<List<dynamic>>('libraryFilter', const [])).cast<String>());
  bool get finishedNotice => _get('finishedNotice', true);

  String get readerFont => _get('readerFont', 'Reddit Sans');
  double get readerSize => _get('readerSize', 18.0);
  double get readerLine => _get('readerLine', 1.61);
  double get readerMargin => _get('readerMargin', 24.0);
  double get readerGap => _get('readerGap', 1.0);
  String get readerTheme => _get('readerTheme', 'app');
  bool get readerJustify => _get('readerJustify', false);
  PageStyle get readerStyle => PageStyle.values.byName(_get('readerStyle', 'paged'));
  bool get readerTwoPage => _get('readerTwoPage', true);
  bool get readerAwake => _get('readerAwake', false);
  bool get volumeKeys => _get('volumeKeys', false);
  String get tapZones => _get('tapZones', 'sides');

  String get pdfLayout => _get('pdfLayout', 'scroll');
  String get pdfPaper => _get('pdfPaper', 'original');

  String get comicMode => _get('comicMode', 'ltr');
  String get comicLayout => _get('comicLayout', _desk ? 'auto' : 'single');
  String get comicScale => _get('comicScale', _desk ? 'page' : 'width');
  bool get comicCrop => _get('comicCrop', false);
  bool get comicAwake => _get('comicAwake', true);

  double get speed => _get('speed', 1.0);
  String get sleep => _get('sleep', 'off');
  int get skipBack => _get('skipBack', 15);
  int get skipForward => _get('skipForward', 30);
  bool get skipSilence => _get('skipSilence', false);
  double get boost => _get('boost', 0.0);

  /// The voice that was picked, or null while nobody did.
  String? get voice => _get<String?>('voice', null);

  /// Only offered where even Quick is slower than speech.
  bool get systemVoiceOnSlow => _get('systemVoiceOnSlow', false);

  /// Minutes of speech that are made before the reading begins, or "safe".
  String get speechAhead => _get('speechAhead', '10');

  /// Megabytes of made speech that are kept.
  int get speechRoom => _get('speechRoom', 500);

  /// When whole books are converted.
  bool get convertCharging => _get('convertCharging', false);
  bool get convertNight => _get('convertNight', false);
  bool get convertCool => _get('convertCool', true);

  /// When incognito was on, from and to. What was read then is never shared.
  List<List<int>> get quietTimes => [for (final q in _get<List<dynamic>>('quietTimes', const [])) (q as List).cast<int>()];

  bool get buddyOn => _get('buddyOn', true);
  String get buddy => _get('buddy', 'silk');
  String get buddySize => _get('buddySize', 'medium');
  bool get buddyReduceMotion => _get('buddyReduceMotion', true);

  bool get motion => _get('motion', true);
  Strength get motionStrength => Strength.values.asNameMap()[_get('motionStrength', 'normal')] ?? Strength.normal;

  /// Families that are switched off.
  Set<Style> get motionOff => {for (final n in _get<List<dynamic>>('motionOff', const [])) ?Style.values.asNameMap()[n]};

  /// The places that wear something else than usual: a control like manga.button, or plain.
  Map<Place, String> get motionPlaces => {for (final e in _get<Map<String, dynamic>>('motionPlaces', const {}).entries) ?Place.values.asNameMap()[e.key]: '${e.value}'};
  bool get motionReduce => _get('motionReduce', true);
  bool get haptics => _get('haptics', true);

  /// full, short or off. Null is the usual: the long one on the first start and after an update.
  String? get splash => _get<String?>('splash', null);

  /// The language of the sound words, when it isn't that of the app.
  String? get soundWords => _get<String?>('soundWords', null);

  /// The language of the app. A new reader has that of the device from the first moment, see [welcomeDue].
  String get lang => _get('lang', 'en');

  bool get liveProgress => _get('liveProgress', true);

  /// Minutes after midnight, or null when no reminder is wanted.
  int? get nudgeAt => _get<int?>('nudgeAt', null);

  /// Unlocks what Pro will hold, without a purchase. Nothing is sold yet.
  bool get proPreview => _get('proPreview', false);
  String? get pinHash => _get<String?>('pinHash', null);
  String? get syncFolder => _get<String?>('syncFolder', null);
  int get syncedAt => _get('syncedAt', 0);
  String get deviceName => _get('deviceName', '');
  String get deviceId => _get('deviceId', '');
}
