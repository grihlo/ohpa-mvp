import '../models/analysis.dart';
import '../models/band.dart';
import '../models/score_result.dart';
import '../models/wearable_sample.dart';

double _clamp(double v, double lo, double hi) =>
    v < lo ? lo : (v > hi ? hi : v);

ScoreResult score(Analysis a, WearableSample w) {
  final physio = _clamp(
    50 + (w.sleepHrs - 6.5) * 9 - (w.restHR - 66) * 0.9 + (w.steps - 2500) / 220,
    0,
    100,
  );
  final mental = _clamp(
    68 + (a.positiveHits - a.negativeHits) * 9 - (a.medsTaken ? 0 : 12),
    0,
    100,
  );
  final raw = (0.5 * physio + 0.5 * mental).round();
  final clamped = raw < 38 ? 38 : (raw > 96 ? 96 : raw);

  final flags = <String>[];
  if (!a.medsTaken) flags.add('missed_meds');

  return ScoreResult(
    score: clamped,
    band: bandForScore(clamped),
    subscores: {'physio': physio, 'mental': mental},
    flags: flags,
  );
}
