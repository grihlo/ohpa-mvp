import 'package:flutter/material.dart';
import '../main.dart' show repo;
import '../models/band.dart';
import '../models/check_in.dart';
import 'widgets/score_badge.dart';
import 'widgets/trend_line.dart';
import 'checkin_screen.dart';
import 'partner_view_screen.dart';

class DashboardScreen extends StatefulWidget {
  final String relationshipId;
  const DashboardScreen({super.key, required this.relationshipId});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  List<int> _history = [];
  CheckIn? _today;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await repo.seedHistoryIfEmpty(widget.relationshipId);
    final hist = await repo.myScoreHistory(widget.relationshipId);
    setState(() {
      _history = hist;
      _loading = false;
    });
  }

  Future<void> _startCheckIn() async {
    final result = await Navigator.push<CheckIn>(
      context,
      MaterialPageRoute(
        builder: (_) => CheckInScreen(relationshipId: widget.relationshipId),
      ),
    );
    if (result != null) {
      setState(() => _today = result);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final score = _today?.score ?? (_history.isNotEmpty ? _history.last : null);
    final band = score == null ? null : bandForScore(score);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your day'),
        actions: [
          IconButton(
            icon: const Icon(Icons.favorite),
            tooltip: 'Partner view',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    PartnerViewScreen(relationshipId: widget.relationshipId),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startCheckIn,
        icon: const Icon(Icons.mic),
        label: const Text('Check in'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text('Today', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                if (band != null)
                  ScoreBadge(score: score!, band: band)
                else
                  const Text('No check-in yet today. Tap "Check in".'),
                const SizedBox(height: 28),
                Text('Trend', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 12),
                TrendLine(scores: _history),
                const SizedBox(height: 28),
                if (_today != null) ...[
                  Text('How you came across',
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  _field('Mood', _today!.analysis.mood),
                  _field('Energy', _today!.analysis.energy),
                  _field('Sleep', _today!.analysis.sleep),
                  _field('Activity', _today!.analysis.activity),
                  _field('Meds taken', _today!.analysis.medsTaken ? 'yes' : 'no'),
                  const SizedBox(height: 28),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.watch),
                      title: const Text('Oura · demo data'),
                      subtitle: Text(
                          'Sleep ${_today!.wearable.sleepHrs.toStringAsFixed(1)}h · '
                          'Resting HR ${_today!.wearable.restHR} · '
                          '${_today!.wearable.steps} steps'),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _field(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(value),
          ],
        ),
      );
}
