import 'package:flutter_test/flutter_test.dart';
import 'package:tether/services/analyzer.dart';

void main() {
  test('counts positive language and marks meds taken', () {
    final a = keywordFallbackAnalysis(
      'I feel good and well rested, lots of energy. I took my pills this morning.',
    );
    expect(a.positiveHits, greaterThan(a.negativeHits));
    expect(a.medsTaken, isTrue);
    expect(a.sentiment, 'positive');
    expect(a.summary, isNotEmpty);
  });

  test('detects missed medication and negative sentiment', () {
    final a = keywordFallbackAnalysis(
      'Feeling tired and in pain today. I forgot to take my medication.',
    );
    expect(a.medsTaken, isFalse);
    expect(a.negativeHits, greaterThan(0));
    expect(a.sentiment, 'negative');
  });

  test('neutral text yields neutral sentiment and meds assumed taken', () {
    final a = keywordFallbackAnalysis('It is Tuesday. The weather is grey.');
    expect(a.sentiment, 'neutral');
    expect(a.medsTaken, isTrue); // no missed-meds cue => assume taken
  });
}
