enum RedFlagType { missedMeds, scoreDrop, missedCheckIns }

class RedFlag {
  final RedFlagType type;
  final String message; // content-light, framed as "reach out"
  const RedFlag(this.type, this.message);
}

class AlertEngine {
  final int scoreDropThreshold;
  final int missedDaysThreshold;
  const AlertEngine(
      {this.scoreDropThreshold = 15, this.missedDaysThreshold = 3});

  List<RedFlag> evaluate({
    required int score,
    required int? previousScore,
    required List<String> flags,
    required int missedDays,
  }) {
    final out = <RedFlag>[];
    if (flags.contains('missed_meds')) {
      out.add(const RedFlag(RedFlagType.missedMeds,
          'A medication may have been missed — a good moment to reach out.'));
    }
    if (previousScore != null && (previousScore - score) >= scoreDropThreshold) {
      out.add(const RedFlag(RedFlagType.scoreDrop,
          "Today's score dropped noticeably — might be worth reaching out."));
    }
    if (missedDays >= missedDaysThreshold) {
      out.add(RedFlag(RedFlagType.missedCheckIns,
          'No check-in for $missedDays days — consider reaching out.'));
    }
    return out;
  }
}
