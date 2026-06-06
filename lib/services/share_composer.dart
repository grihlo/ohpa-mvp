import '../models/band.dart';

String defaultMessageForBand(Band band) {
  switch (band) {
    case Band.thriving:
    case Band.steady:
      return "I'm doing good today — all's well, don't worry about me. ♥";
    case Band.keepAnEye:
      return "Bit of a quiet day, but I'm okay. Thinking of you.";
    case Band.worthACall:
      return "Not my best day today. Would be lovely to hear your voice.";
  }
}

/// The honest layer, always attached to a share (never silently suppressible).
String attachScoreLine(int score, Band band) =>
    'My score today: $score · ${band.label}';
