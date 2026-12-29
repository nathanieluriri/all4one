import 'dart:ffi';
import 'dart:io';

/// Hands freed memory back to the system, which the C library otherwise keeps
/// for later. Without it a freed model still counts against the app.
void giveBack() {
  try {
    final c = DynamicLibrary.process();
    if (Platform.isLinux) {
      c.lookupFunction<Int32 Function(Size), int Function(int)>('malloc_trim')(0);
    } else if (Platform.isAndroid) {
      const purge = -101;
      c.lookupFunction<Int32 Function(Int32, Int32), int Function(int, int)>('mallopt')(purge, 0);
    }
  } on ArgumentError {
    // An older system doesn't have it.
  }
}
