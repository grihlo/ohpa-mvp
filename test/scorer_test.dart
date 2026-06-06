import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/analysis.dart';
import 'package:tether/models/band.dart';
import 'package:tether/models/wearable_sample.dart';
import 'package:tether/services/scorer.dart';

Analysis _analysis({
  required int pos,
  required int neg,
  required bool missedMeds,
}) =>
    Analysis(
      mood: 'ok',
      energy: 'ok',
      sleep: 'ok',
      activity: 'ok',
      medsTaken: !missedMeds,
      sentiment: 'neutral',
      summary: '',
      positiveHits: pos,
      negativeHits: neg,
    );

void main() {
  test('steady case scores 79', () {
    final r = score(
      _analysis(pos: 3, neg: 1, missedMeds: false),
      const WearableSample(sleepHrs: 7.5, restHR: 60, steps: 4000),
    );
    expect(r.score, 79);
    expect(r.band, Band.steady);
    expect(r.subscores['physio']!.round(), 71);
    expect(r.subscores['mental'], 86);
    expect(r.flags, isEmpty);
  });

  test('worst case clamps to floor 38 and flags missed meds', () {
    final r = score(
      _analysis(pos: 0, neg: 4, missedMeds: true),
      const WearableSample(sleepHrs: 5.0, restHR: 75, steps: 1000),
    );
    expect(r.score, 38);
    expect(r.band, Band.worthACall);
    expect(r.flags, contains('missed_meds'));
  });

  test('best case clamps to ceiling 96', () {
    final r = score(
      _analysis(pos: 6, neg: 0, missedMeds: false),
      const WearableSample(sleepHrs: 9.0, restHR: 50, steps: 10000),
    );
    expect(r.score, 96);
    expect(r.band, Band.thriving);
  });

  test('balanced case scores 63 (Keep an eye)', () {
    // Spec §5 formula: physio=58.57, mental=68, raw=round(63.29)=63.
    // (The plan's reference table listed physio 63.77 / score 66 in error;
    //  the authoritative formula and the other three vectors yield 63.)
    final r = score(
      _analysis(pos: 2, neg: 2, missedMeds: false),
      const WearableSample(sleepHrs: 7.0, restHR: 64, steps: 3000),
    );
    expect(r.score, 63);
    expect(r.band, Band.keepAnEye);
  });
}
