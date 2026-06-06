import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/band.dart';
import 'package:tether/services/share_composer.dart';

void main() {
  test('default message per band matches Appendix B', () {
    expect(defaultMessageForBand(Band.thriving),
        "I'm doing good today — all's well, don't worry about me. ♥");
    expect(defaultMessageForBand(Band.steady),
        "I'm doing good today — all's well, don't worry about me. ♥");
    expect(defaultMessageForBand(Band.keepAnEye),
        "Bit of a quiet day, but I'm okay. Thinking of you.");
    expect(defaultMessageForBand(Band.worthACall),
        "Not my best day today. Would be lovely to hear your voice.");
  });

  test('attached score line is appended verbatim', () {
    expect(attachScoreLine(58, Band.keepAnEye),
        'My score today: 58 · Keep an eye');
  });
}
