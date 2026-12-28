import 'dart:io';

import 'package:window_manager/window_manager.dart';

final canFullScreen = Platform.isLinux || Platform.isWindows;

Future<void> toggleFullScreen() async {
  if (canFullScreen) await windowManager.setFullScreen(!await windowManager.isFullScreen());
}

Future<void> leaveFullScreen() async {
  if (canFullScreen && await windowManager.isFullScreen()) await windowManager.setFullScreen(false);
}
