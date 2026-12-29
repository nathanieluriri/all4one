import 'dart:async';
import 'dart:io';

import 'package:all4one/data/lang.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Lang.put('en', File('assets/lang/en.json').readAsStringSync());
  await testMain();
}
