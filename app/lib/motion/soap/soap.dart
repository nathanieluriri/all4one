import '../control.dart';
import 'dial.dart';
import 'fab.dart';
import 'hold_button.dart';
import 'menu.dart';
import 'notifications.dart';
import 'paint.dart';
import 'pull_refresh.dart';
import 'slider.dart';
import 'tags.dart';

/// The shader is loaded as soon as anybody asks for a control, so that the first menu has its film at once.
final soapControls = () {
  Soap.load();
  return <Control>[
    soapSlider,
    soapHoldButton,
    soapPullRefresh,
    soapMenu,
    soapFab,
    soapNotifications,
    soapTags,
    soapDial,
  ];
}();
