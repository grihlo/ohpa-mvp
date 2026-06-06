import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/secrets.dart';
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
  // Content-light, sentiment-derived summary. Deliberately NOT a verbatim slice
  // of the transcript: the summary is synced in structured_report, and raw
  // transcript text must never leave the device (spec §11).
  final summary = switch (sentiment) {
    'positive' => 'Sounds like a good day overall.',
    'negative' => 'Sounds like a tougher day today.',
    _ => 'A steady, ordinary day.',
  };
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

class Analyzer {
  final http.Client _client;
  Analyzer({http.Client? client}) : _client = client ?? http.Client();

  static const _system =
      'You analyze a short spoken daily well-being check-in. '
      'Return ONLY a JSON object with keys: '
      'mood (one word), energy (one word), sleep (one word), activity (one word), '
      'medsTaken (boolean: false ONLY if they say they forgot/missed/skipped a dose), '
      'sentiment ("positive"|"neutral"|"negative"), summary (one warm sentence), '
      'positiveHits (integer count of positive cues), negativeHits (integer count of negative cues). '
      'No prose, no markdown fences.';

  Future<Analysis> analyze(String transcript) async {
    try {
      final res = await _client
          .post(
            Uri.parse('${Secrets.geminiBaseUrl}/chat/completions'),
            headers: {
              'Authorization': 'Bearer ${Secrets.geminiApiKey}',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'model': Secrets.geminiModel,
              'response_format': {'type': 'json_object'},
              'messages': [
                {'role': 'system', 'content': _system},
                {'role': 'user', 'content': transcript},
              ],
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (res.statusCode != 200) return keywordFallbackAnalysis(transcript);
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final content = body['choices']?[0]?['message']?['content'] as String?;
      if (content == null) return keywordFallbackAnalysis(transcript);
      final parsed = jsonDecode(_stripFences(content)) as Map<String, dynamic>;
      return Analysis.fromJson(parsed);
    } catch (_) {
      return keywordFallbackAnalysis(transcript);
    }
  }

  static String _stripFences(String s) {
    final t = s.trim();
    if (t.startsWith('```')) {
      return t
          .replaceFirst(RegExp(r'^```[a-zA-Z]*\n?'), '')
          .replaceFirst(RegExp(r'```$'), '')
          .trim();
    }
    return t;
  }
}
