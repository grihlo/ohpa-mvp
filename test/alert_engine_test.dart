import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/alert_engine.dart';

void main() {
  const engine = AlertEngine();

  test('missed meds raises a content-light reach-out flag', () {
    final flags = engine.evaluate(
      score: 70, previousScore: 72, flags: ['missed_meds'], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.missedMeds), isTrue);
    expect(flags.first.message.toLowerCase(), contains('reach out'));
  });

  test('sharp score drop (>=15) raises a flag', () {
    final flags = engine.evaluate(
      score: 55, previousScore: 74, flags: [], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.scoreDrop), isTrue);
  });

  test('small drop does not raise a flag', () {
    final flags = engine.evaluate(
      score: 68, previousScore: 74, flags: [], missedDays: 0,
    );
    expect(flags.any((f) => f.type == RedFlagType.scoreDrop), isFalse);
  });

  test('three or more missed days raises a flag', () {
    final flags = engine.evaluate(
      score: 80, previousScore: 80, flags: [], missedDays: 3,
    );
    expect(flags.any((f) => f.type == RedFlagType.missedCheckIns), isTrue);
  });

  test('healthy steady day raises nothing', () {
    final flags = engine.evaluate(
      score: 80, previousScore: 78, flags: [], missedDays: 0,
    );
    expect(flags, isEmpty);
  });
}
