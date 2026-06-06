class Analysis {
  final String mood;
  final String energy;
  final String sleep;
  final String activity;
  final bool medsTaken;
  final String sentiment; // 'positive' | 'neutral' | 'negative'
  final String summary;
  final int positiveHits;
  final int negativeHits;

  const Analysis({
    required this.mood,
    required this.energy,
    required this.sleep,
    required this.activity,
    required this.medsTaken,
    required this.sentiment,
    required this.summary,
    required this.positiveHits,
    required this.negativeHits,
  });

  Map<String, dynamic> toJson() => {
        'mood': mood,
        'energy': energy,
        'sleep': sleep,
        'activity': activity,
        'medsTaken': medsTaken,
        'sentiment': sentiment,
        'summary': summary,
        'positiveHits': positiveHits,
        'negativeHits': negativeHits,
      };

  factory Analysis.fromJson(Map<String, dynamic> j) => Analysis(
        mood: (j['mood'] ?? 'unknown').toString(),
        energy: (j['energy'] ?? 'unknown').toString(),
        sleep: (j['sleep'] ?? 'unknown').toString(),
        activity: (j['activity'] ?? 'unknown').toString(),
        medsTaken: j['medsTaken'] == true,
        sentiment: (j['sentiment'] ?? 'neutral').toString(),
        summary: (j['summary'] ?? '').toString(),
        positiveHits: (j['positiveHits'] as num?)?.toInt() ?? 0,
        negativeHits: (j['negativeHits'] as num?)?.toInt() ?? 0,
      );
}
