import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/transcriber.dart';

void main() {
  test('CannedTranscriber returns a fixed realistic transcript', () async {
    final t = CannedTranscriber();
    final out = await t.transcribe('ignored-audio-path');
    expect(out, contains('slept'));
    expect(out.length, greaterThan(40));
  });

  test('a custom canned transcript can be injected for varied demos', () async {
    final t = CannedTranscriber(transcript: 'I forgot my pills and feel tired.');
    expect(await t.transcribe('x'), 'I forgot my pills and feel tired.');
  });
}
