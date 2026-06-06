import '../models/wearable_sample.dart';

abstract class WearableProvider {
  WearableSample sampleFor(String userId, DateTime date);
}

/// Deterministic, demo-only Oura stand-in. Same (userId, date) -> same sample.
class MockOuraProvider implements WearableProvider {
  @override
  WearableSample sampleFor(String userId, DateTime date) {
    final seed =
        userId.hashCode ^ (date.year * 10000 + date.month * 100 + date.day);
    final r = seed & 0x7fffffff;
    return WearableSample(
      sleepHrs: 6.0 + (r % 21) / 10.0, // 6.0 .. 8.0
      restHR: 58 + (r % 13), // 58 .. 70
      steps: 1000 + (r % 5001), // 1000 .. 6000
    );
  }
}
