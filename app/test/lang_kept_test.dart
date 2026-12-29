import 'dart:async';
import 'dart:io';

import 'package:all4one/audio/speech.dart';
import 'package:all4one/audio/voices.dart';
import 'package:all4one/data/lang.dart';
import 'package:all4one/platform/work.dart';
import 'package:all4one/ui/app.dart';
import 'package:flutter_test/flutter_test.dart';

/// What is kept for later is said in the language of that moment.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Lang.use('en'));

  test('errors, jobs, voices and places follow a change of language', () async {
    final dir = Directory.systemTemp.createTempSync('a4kept');
    app = App.open(dir.path);
    Lang.put('fr', '{"voice.noRoom": "Plus de place.", "voice.fitting.computer": "Essai", "voice.accent.british": "Anglais britannique"}');
    final speech = app.narrator.speech..trouble = () => noRoom;
    final end = Completer<void>(), job = Work.run(() => tHere('voice.fitting'), (_) => end.future);
    expect([speech.problem, Work.jobs.single.label], [noRoom, 'Fitting the voice to this computer']);
    await Lang.use('fr');
    expect([speech.problem, speech.problem == noRoom, Work.jobs.single.label], ['Plus de place.', true, 'Essai']);
    expect(naturalVoices.last.accent, 'Anglais britannique');
    expect(naturalVoices.last.name, 'Fable');
    end.complete();
    await job;
    app.store.close();
    dir.deleteSync(recursive: true);
  });
}
