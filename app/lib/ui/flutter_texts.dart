import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../data/lang.dart';

/// What Flutter itself says. Its own texts cover seven of our languages beside English, and the other four read ours.
final flutterTexts = <LocalizationsDelegate<dynamic>>[
  const _Ours<MaterialLocalizations>(_Material()),
  const _Ours<WidgetsLocalizations>(_Widgets()),
  for (final d in GlobalMaterialLocalizations.delegates) _Theirs(d),
];

bool _known(Locale l) => GlobalMaterialLocalizations.delegate.isSupported(l);

class _Ours<L> extends LocalizationsDelegate<L> {
  const _Ours(this.texts);
  final L texts;
  @override
  bool isSupported(Locale locale) => !_known(locale);
  @override
  Future<L> load(Locale locale) => SynchronousFuture(texts);
  @override
  bool shouldReload(_Ours<L> old) => false;
}

/// English comes with Flutter and doesn't need the dates of a hundred languages. A kind of texts that we have none of,
/// for the controls of Apple's devices, is English in our four.
class _Theirs extends LocalizationsDelegate<dynamic> {
  const _Theirs(this.from);
  final LocalizationsDelegate<dynamic> from;
  @override
  Type get type => from.type;
  @override
  bool isSupported(Locale locale) => locale.languageCode != 'en';
  @override
  Future<dynamic> load(Locale locale) => from.load(_known(locale) ? locale : const Locale('en'));
  @override
  bool shouldReload(_Theirs old) => false;
}

class _Widgets extends DefaultWidgetsLocalizations {
  const _Widgets();
  @override
  String get copyButtonLabel => t('flutter.copy');
  @override
  String get cutButtonLabel => t('flutter.cut');
  @override
  String get pasteButtonLabel => t('flutter.paste');
  @override
  String get selectAllButtonLabel => t('flutter.selectAll');
  @override
  String get lookUpButtonLabel => t('flutter.lookUp');
  @override
  String get searchWebButtonLabel => t('flutter.searchWeb');
  @override
  String get shareButtonLabel => t('flutter.share');
  @override
  String get reorderItemUp => t('flutter.moveUp');
  @override
  String get reorderItemDown => t('flutter.moveDown');
  @override
  String get reorderItemToStart => t('flutter.moveToStart');
  @override
  String get reorderItemToEnd => t('flutter.moveToEnd');
}

class _Material extends DefaultMaterialLocalizations {
  const _Material();
  @override
  String get okButtonLabel => t('flutter.ok');
  @override
  String get cancelButtonLabel => t('flutter.cancel');
  @override
  String get closeButtonLabel => t('flutter.close');
  @override
  String get closeButtonTooltip => t('flutter.close');
  @override
  String get continueButtonLabel => t('flutter.goOn');
  @override
  String get saveButtonLabel => t('flutter.save');
  @override
  String get backButtonTooltip => t('flutter.back');
  @override
  String get deleteButtonTooltip => t('flutter.delete');
  @override
  String get clearButtonTooltip => t('flutter.clear');
  @override
  String get moreButtonTooltip => t('flutter.more');
  @override
  String get showMenuTooltip => t('flutter.showMenu');
  @override
  String get copyButtonLabel => t('flutter.copy');
  @override
  String get cutButtonLabel => t('flutter.cut');
  @override
  String get pasteButtonLabel => t('flutter.paste');
  @override
  String get selectAllButtonLabel => t('flutter.selectAll');
  @override
  String get lookUpButtonLabel => t('flutter.lookUp');
  @override
  String get searchWebButtonLabel => t('flutter.searchWeb');
  @override
  String get shareButtonLabel => t('flutter.share');
  @override
  String get searchFieldLabel => t('flutter.search');
  @override
  String get modalBarrierDismissLabel => t('flutter.dismiss');
  @override
  String get menuDismissLabel => t('flutter.dismissMenu');
  @override
  String get popupMenuLabel => t('flutter.menu');
  @override
  String get dialogLabel => t('flutter.dialog');
  @override
  String get alertDialogLabel => t('flutter.alert');
  @override
  String get bottomSheetLabel => t('flutter.sheet');
  @override
  String get scrimLabel => t('flutter.dismiss');
  @override
  String scrimOnTapHint(String modalRouteContentName) => t('flutter.dismiss');
  @override
  String tabLabel({required int tabIndex, required int tabCount}) => t('flutter.tab', {'tab': tabIndex, 'tabs': tabCount});
  @override
  String get anteMeridiemAbbreviation => t('flutter.am');
  @override
  String get postMeridiemAbbreviation => t('flutter.pm');
  @override
  String get timePickerDialHelpText => t('flutter.pickTime');
  @override
  String get timePickerInputHelpText => t('flutter.typeTime');
  @override
  String get timePickerHourLabel => t('flutter.hour');
  @override
  String get timePickerMinuteLabel => t('flutter.minute');
  @override
  String get timePickerHourModeAnnouncement => t('flutter.pickHours');
  @override
  String get timePickerMinuteModeAnnouncement => t('flutter.pickMinutes');
  @override
  String get invalidTimeLabel => t('flutter.wrongTime');
  @override
  String get dialModeButtonLabel => t('flutter.toDial');
  @override
  String get inputTimeModeButtonLabel => t('flutter.toTyping');
}
