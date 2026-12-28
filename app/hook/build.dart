import 'dart:io';

import 'package:code_assets/code_assets.dart';
import 'package:hooks/hooks.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

void main(List<String> args) => build(args, (input, output) async {
      if (!input.config.buildCodeAssets) return;
      final root = input.packageRoot.toFilePath();
      final windows = input.config.code.targetOS == OS.windows;
      List<String> sources(String dir) => [
            for (final f in Directory('$root/native/$dir').listSync().whereType<File>())
              if (f.path.endsWith('.c')) 'native/$dir/${f.uri.pathSegments.last}',
          ]..sort();
      await CBuilder.library(
        name: 'a4unpack',
        assetName: 'formats/unpack.dart',
        sources: ['native/unpack.c', ...sources('libarchive'), ...sources('lzma'), ...sources('bzip2')],
        includes: ['native/libarchive', 'native/bzip2'],
        defines: {'HAVE_CONFIG_H': '1', 'LIBARCHIVE_STATIC': null, 'Z7_PPMD_SUPPORT': null, 'HAVE_BZLIB_H': '1', 'BZ_NO_STDIO': null, if (windows) 'WIN32': null},
        libraries: [if (windows) ...['advapi32', 'user32', 'oleaut32']],
        std: 'c11',
      ).run(input: input, output: output);
    });
