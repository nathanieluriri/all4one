import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Puts capital letters and stops into words that were heard, so they can be cut
/// into lines that make sense. [data] holds each word with its two times.
Future<List<Object?>> punctuate(String dir, List<dynamic> data) => Isolate.run(() {
      sherpa.initBindings();
      final model = sherpa.OnlinePunctuation(
        config: sherpa.OnlinePunctuationConfig(
          model: sherpa.OnlinePunctuationModelConfig(cnnBiLstm: p.join(dir, 'model.int8.onnx'), bpeVocab: p.join(dir, 'bpe.vocab'), numThreads: max(1, Platform.numberOfProcessors ~/ 4)),
        ),
      );
      try {
        final n = data.length ~/ 3, out = <Object?>[];
        String word(int i) => data[i * 3] as String;
        int from(int i) => data[i * 3 + 1] as int;
        int to(int i) => data[i * 3 + 2] as int;
        var a = 0;
        while (a < n) {
          // Pieces end at the longest pause, so few sentences are cut in two.
          var b = min(n, a + 90);
          if (b < n) {
            var best = b, long = -1;
            for (var i = a + 40; i < b; i++) {
              if (from(i) - to(i - 1) > long) {
                long = from(i) - to(i - 1);
                best = i;
              }
            }
            b = best;
          }
          final words = [for (var i = a; i < b; i++) word(i)];
          final said = model.addPunct(words.join(' ').toLowerCase()).trim().split(RegExp(r'\s+'));
          for (var i = a; i < b; i++) {
            var w = said.length == words.length ? said[i - a] : words[i - a];
            // A long silence ends a sentence whatever the model thinks.
            final quiet = i + 1 < n ? from(i + 1) - to(i) : 9999;
            if (quiet > 1100 && RegExp(r'[\p{L}\p{N}]$', unicode: true).hasMatch(w)) w = '$w.';
            final start = i == 0 || out.isNotEmpty && RegExp(r'[.!?]$').hasMatch(out[out.length - 3]! as String);
            if (start) w = w.replaceFirstMapped(RegExp(r'^\P{L}*\p{Ll}', unicode: true), (m) => m[0]!.toUpperCase());
            if (RegExp(r"^i('|$)").hasMatch(w)) w = 'I${w.substring(1)}';
            out.addAll([w, from(i), to(i)]);
          }
          a = b;
        }
        return out;
      } finally {
        model.free();
      }
    });
