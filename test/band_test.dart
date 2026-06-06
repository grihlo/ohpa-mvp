import 'package:flutter_test/flutter_test.dart';
import 'package:tether/models/band.dart';

void main() {
  test('bandForScore maps each range to the correct band', () {
    expect(bandForScore(96), Band.thriving);
    expect(bandForScore(80), Band.thriving);
    expect(bandForScore(79), Band.steady);
    expect(bandForScore(66), Band.steady);
    expect(bandForScore(65), Band.keepAnEye);
    expect(bandForScore(52), Band.keepAnEye);
    expect(bandForScore(51), Band.worthACall);
    expect(bandForScore(38), Band.worthACall);
  });

  test('band labels and wire ids are stable', () {
    expect(Band.thriving.label, 'Thriving');
    expect(Band.keepAnEye.label, 'Keep an eye');
    expect(Band.worthACall.id, 'worth_a_call');
    expect(bandFromId('keep_an_eye'), Band.keepAnEye);
  });
}
