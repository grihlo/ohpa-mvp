import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/analyzer.dart';
import 'package:tether/services/check_in_service.dart';
import 'package:tether/services/transcriber.dart';
import 'package:tether/services/wearable_provider.dart';

void main() {
  test('runs the full loop offline with canned transcript', () async {
    final service = CheckInService(
      transcriber: CannedTranscriber(
          transcript: 'I slept well and feel good. I took my pills.'),
      analyze: (t) async => keywordFallbackAnalysis(t), // pure, offline
      wearable: MockOuraProvider(),
    );

    final checkIn = await service.run(
      userId: 'user-1',
      date: DateTime(2026, 6, 6),
      audioPath: null,
    );

    expect(checkIn.transcript, contains('slept well'));
    expect(checkIn.score, inInclusiveRange(38, 96));
    expect(checkIn.analysis.medsTaken, isTrue);
    // structured report must NOT carry the transcript (local-only).
    expect(checkIn.structuredReport().toString().contains('slept well'), isFalse);
  });
}
