import 'package:flutter/material.dart';

enum Band {
  thriving('Thriving', 'thriving', Color(0xFF2E7D32)),
  steady('Steady', 'steady', Color(0xFF558B2F)),
  keepAnEye('Keep an eye', 'keep_an_eye', Color(0xFFF9A825)),
  worthACall('Worth a call', 'worth_a_call', Color(0xFFC62828));

  const Band(this.label, this.id, this.color);
  final String label;
  final String id;
  final Color color;
}

Band bandForScore(int score) {
  if (score >= 80) return Band.thriving;
  if (score >= 66) return Band.steady;
  if (score >= 52) return Band.keepAnEye;
  return Band.worthACall;
}

Band bandFromId(String id) =>
    Band.values.firstWhere((b) => b.id == id, orElse: () => Band.steady);
