import '../models/analysis.dart';
import '../models/check_in.dart';
import 'scorer.dart';
import 'transcriber.dart';
import 'wearable_provider.dart';

/// Signature shared by Analyzer.analyze and keywordFallbackAnalysis.
typedef AnalyzeFn = Future<Analysis> Function(String transcript);

class CheckInService {
  final Transcriber transcriber;
  final AnalyzeFn _analyze;
  final WearableProvider wearable;

  CheckInService({
    required this.transcriber,
    required AnalyzeFn analyze,
    required this.wearable,
    // ignore: prefer_initializing_formals -- keep the public `analyze:` arg name
  }) : _analyze = analyze;

  Future<CheckIn> run({
    required String userId,
    required DateTime date,
    required String? audioPath,
  }) async {
    final transcript = await transcriber.transcribe(audioPath ?? '');
    final analysis = await _analyze(transcript);
    final sample = wearable.sampleFor(userId, date);
    final result = score(analysis, sample);
    return CheckIn(
      transcript: transcript,
      audioPath: audioPath,
      analysis: analysis,
      wearable: sample,
      result: result,
      ts: date,
    );
  }
}
