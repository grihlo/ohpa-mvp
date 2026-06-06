import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class TrendLine extends StatelessWidget {
  final List<int> scores; // oldest -> newest
  const TrendLine({super.key, required this.scores});

  @override
  Widget build(BuildContext context) {
    if (scores.isEmpty) {
      return const SizedBox(
          height: 160, child: Center(child: Text('No history yet')));
    }
    final spots = [
      for (var i = 0; i < scores.length; i++)
        FlSpot(i.toDouble(), scores[i].toDouble()),
    ];
    return SizedBox(
      height: 160,
      child: LineChart(
        LineChartData(
          minY: 30,
          maxY: 100,
          titlesData: const FlTitlesData(show: false),
          gridData: const FlGridData(show: true, drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              barWidth: 3,
              color: Theme.of(context).colorScheme.primary,
              dotData: const FlDotData(show: true),
            ),
          ],
        ),
      ),
    );
  }
}
