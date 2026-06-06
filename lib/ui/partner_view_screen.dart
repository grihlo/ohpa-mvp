import 'package:flutter/material.dart';
import '../main.dart' show repo;
import '../models/band.dart';
import '../services/alert_engine.dart';
import 'widgets/trend_line.dart';

class PartnerViewScreen extends StatefulWidget {
  final String relationshipId;
  const PartnerViewScreen({super.key, required this.relationshipId});

  @override
  State<PartnerViewScreen> createState() => _PartnerViewScreenState();
}

class _PartnerViewScreenState extends State<PartnerViewScreen> {
  List<int> _partnerHistory = [];
  List<RedFlag> _flags = [];
  static const _engine = AlertEngine();

  @override
  void initState() {
    super.initState();
    _loadAlerts();
  }

  Future<void> _loadAlerts() async {
    final hist = await repo.partnerScoreHistory(widget.relationshipId);
    final missed = await repo.partnerMissedDays(widget.relationshipId);
    final score = hist.isNotEmpty ? hist.last : 0;
    final prev = hist.length >= 2 ? hist[hist.length - 2] : null;
    setState(() {
      _partnerHistory = hist;
      _flags = _engine.evaluate(
        score: score,
        previousScore: prev,
        flags: const [], // meds flag arrives via the shared update payload below
        missedDays: missed,
      );
    });
  }

  String _trendSummary() {
    if (_partnerHistory.length < 2) return 'Just getting started.';
    final delta = _partnerHistory.last - _partnerHistory.first;
    if (delta > 5) return 'Trending up this week.';
    if (delta < -5) return 'Sliding the last few days.';
    return 'Steady this week.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your partner')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.sharedUpdatesStream(widget.relationshipId),
        builder: (context, snap) {
          final updates = snap.data ?? const [];
          final latest = updates.isEmpty ? null : updates.first;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              for (final f in _flags)
                Card(
                  color: Colors.red.shade50,
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active,
                        color: Colors.red),
                    title: Text(f.message),
                  ),
                ),
              const SizedBox(height: 8),
              if (latest == null)
                const Text(
                    'No update yet. When your partner shares, it appears here.')
              else
                _updateCard(context, latest),
              const SizedBox(height: 28),
              Text('Their week', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(_trendSummary(), style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 12),
              TrendLine(scores: _partnerHistory),
            ],
          );
        },
      ),
    );
  }

  Widget _updateCard(BuildContext context, Map<String, dynamic> u) {
    final band = bandFromId(u['band'] as String);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(u['message'] as String,
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            Row(children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: band.color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('${u['attached_score']} · ${band.label}',
                    style: TextStyle(
                        color: band.color, fontWeight: FontWeight.bold)),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
