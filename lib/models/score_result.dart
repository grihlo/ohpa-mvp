import 'band.dart';

class ScoreResult {
  final int score;
  final Band band;
  final Map<String, double> subscores; // {'physio': .., 'mental': ..}
  final List<String> flags; // e.g. ['missed_meds']
  const ScoreResult({
    required this.score,
    required this.band,
    required this.subscores,
    required this.flags,
  });
}
