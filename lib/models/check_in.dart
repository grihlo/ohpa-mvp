import 'analysis.dart';
import 'band.dart';
import 'score_result.dart';
import 'wearable_sample.dart';

/// The full local result of one check-in. structuredReport (analysis + wearable)
/// is synced; transcript + audioPath are LOCAL-ONLY and never sent to Supabase.
class CheckIn {
  final String transcript; // local-only
  final String? audioPath; // local-only
  final Analysis analysis;
  final WearableSample wearable;
  final ScoreResult result;
  final DateTime ts;

  const CheckIn({
    required this.transcript,
    required this.audioPath,
    required this.analysis,
    required this.wearable,
    required this.result,
    required this.ts,
  });

  int get score => result.score;
  Band get band => result.band;

  /// Synced payload — deliberately excludes transcript and audioPath.
  Map<String, dynamic> structuredReport() => {
        'analysis': analysis.toJson(),
        'wearable': wearable.toJson(),
        'subscores': result.subscores,
      };
}
