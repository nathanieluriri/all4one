import 'dart:convert';
import 'dart:io';

/// Puts the test files into Dart code, since a test on a phone can't read this
/// computer's folders.
void main() {
  final all = Directory('test/fixtures').listSync().whereType<File>().toList()..sort((a, b) => a.path.compareTo(b.path));
  final out = StringBuffer('const fixtures = <String, String>{\n');
  for (final f in all) {
    out.writeln("  '${f.uri.pathSegments.last}': '${base64Encode(f.readAsBytesSync())}',");
  }
  File('integration_test/fixtures.g.dart').writeAsStringSync('$out};\n');
}
