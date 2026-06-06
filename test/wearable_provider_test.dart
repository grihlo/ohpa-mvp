import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/wearable_provider.dart';

void main() {
  final p = MockOuraProvider();
  final date = DateTime(2026, 6, 6);

  test('values fall inside the documented Oura ranges', () {
    final s = p.sampleFor('user-1', date);
    expect(s.sleepHrs, inInclusiveRange(6.0, 8.0));
    expect(s.restHR, inInclusiveRange(58, 70));
    expect(s.steps, inInclusiveRange(1000, 6000));
  });

  test('same (user, date) is deterministic; different inputs vary', () {
    expect(p.sampleFor('user-1', date).steps,
        p.sampleFor('user-1', date).steps);
    final a = p.sampleFor('user-1', date);
    final b = p.sampleFor('user-2', date);
    final c = p.sampleFor('user-1', DateTime(2026, 6, 7));
    expect(a.steps == b.steps && a.steps == c.steps, isFalse);
  });
}
