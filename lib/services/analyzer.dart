import '../models/analysis.dart';

const _positiveWords = [
  'good', 'great', 'well', 'fine', 'happy', 'rested', 'energy', 'energetic',
  'lovely', 'okay', 'ok', 'better', 'strong', 'calm', 'relaxed',
];
const _negativeWords = [
  'tired', 'bad', 'pain', 'sad', 'ache', 'worse', 'dizzy', 'weak', 'sore',
  'exhausted', 'lonely', 'sick', 'stiff', 'hurts', 'low',
];

// e.g. "forgot to take my pill", "missed my medication", "didn't take my dose"
final _missedMedsRe = RegExp(
  r"(forgot|missed|skipped|didn'?t take)[\w\s,']{0,25}(pill|pills|med|meds|medication|dose)",
  caseSensitive: false,
);

int _countHits(String lower, List<String> words) {
  var n = 0;
  for (final w in words) {
    final re = RegExp(r'\b' + RegExp.escape(w) + r'\b');
    n += re.allMatches(lower).length;
  }
  return n;
}

Analysis keywordFallbackAnalysis(String transcript) {
  final lower = transcript.toLowerCase();
  final pos = _countHits(lower, _positiveWords);
  final neg = _countHits(lower, _negativeWords);
  final medsTaken = !_missedMedsRe.hasMatch(lower);
  final sentiment =
      pos > neg ? 'positive' : (neg > pos ? 'negative' : 'neutral');
  final firstSentence = transcript.split(RegExp(r'(?<=[.!?])\s')).first.trim();
  final summary = firstSentence.isEmpty
      ? 'Check-in recorded.'
      : (firstSentence.length > 120
          ? '${firstSentence.substring(0, 117)}...'
          : firstSentence);
  return Analysis(
    mood: sentiment,
    energy: pos > neg ? 'good' : (neg > pos ? 'low' : 'ok'),
    sleep: lower.contains('slept') || lower.contains('sleep')
        ? 'mentioned'
        : 'unknown',
    activity:
        lower.contains('walk') || lower.contains('steps') ? 'active' : 'unknown',
    medsTaken: medsTaken,
    sentiment: sentiment,
    summary: summary,
    positiveHits: pos,
    negativeHits: neg,
  );
}
