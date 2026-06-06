import 'package:flutter/material.dart';
import '../../models/band.dart';

class ScoreBadge extends StatelessWidget {
  final int score;
  final Band band;
  const ScoreBadge({super.key, required this.score, required this.band});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: band.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: band.color, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$score',
              style: TextStyle(
                  fontSize: 40, fontWeight: FontWeight.bold, color: band.color)),
          const SizedBox(width: 12),
          Text(band.label,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600, color: band.color)),
        ],
      ),
    );
  }
}
