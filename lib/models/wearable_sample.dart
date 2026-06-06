class WearableSample {
  final double sleepHrs;
  final int restHR;
  final int steps;
  const WearableSample({
    required this.sleepHrs,
    required this.restHR,
    required this.steps,
  });

  Map<String, dynamic> toJson() =>
      {'sleepHrs': sleepHrs, 'restHR': restHR, 'steps': steps};

  factory WearableSample.fromJson(Map<String, dynamic> j) => WearableSample(
        sleepHrs: (j['sleepHrs'] as num).toDouble(),
        restHR: (j['restHR'] as num).toInt(),
        steps: (j['steps'] as num).toInt(),
      );
}
