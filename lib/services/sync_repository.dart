import 'package:supabase_flutter/supabase_flutter.dart';

class SyncRepository {
  final SupabaseClient _db;
  SyncRepository(this._db);

  SupabaseClient get db => _db;
  String get userId => _db.auth.currentUser!.id;

  Future<void> ensureSignedIn() async {
    if (_db.auth.currentUser == null) {
      await _db.auth.signInAnonymously();
    }
    // Upsert a minimal profile row (RLS: id must equal auth.uid()).
    await _db.from('users').upsert({'id': userId}).select();
  }

  /// Create a new relationship; returns its pair code.
  Future<String> createRelationship() async {
    final row = await _db.rpc('create_relationship');
    final map = (row is List) ? row.first as Map : row as Map;
    return map['pair_code'] as String;
  }

  /// Join an existing relationship by code; returns the relationship id.
  Future<String> joinRelationship(String code) async {
    final row = await _db.rpc('join_relationship', params: {'code': code});
    final map = (row is List) ? row.first as Map : row as Map;
    return map['id'] as String;
  }

  /// The relationship the current user belongs to, or null.
  Future<Map<String, dynamic>?> currentRelationship() async {
    final rows = await _db
        .from('relationships')
        .select()
        .or('member_a.eq.$userId,member_b.eq.$userId')
        .limit(1);
    return rows.isEmpty ? null : rows.first;
  }

  /// Push a completed check-in's synced fields (NEVER the transcript/audio).
  Future<void> pushCheckIn({
    required String relationshipId,
    required int score,
    required String bandId,
    required Map<String, dynamic> structuredReport,
    required List<String> flags,
  }) async {
    await _db.from('check_ins').insert({
      'relationship_id': relationshipId,
      'user_id': userId,
      'structured_report': structuredReport,
      'score': score,
      'band': bandId,
      'flags': flags,
    });
  }

  /// This user's check-in scores, oldest -> newest, for the trend line.
  Future<List<int>> myScoreHistory(String relationshipId) async {
    final rows = await _db
        .from('check_ins')
        .select('score, ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', userId)
        .order('ts', ascending: true);
    return [for (final r in rows as List) (r['score'] as num).toInt()];
  }

  /// Seed ~7 days of demo history for this user if none exists yet.
  Future<void> seedHistoryIfEmpty(String relationshipId) async {
    final existing = await myScoreHistory(relationshipId);
    if (existing.isNotEmpty) return;
    const demoScores = [74, 71, 68, 72, 66, 70, 73];
    final now = DateTime.now();
    for (var i = 0; i < demoScores.length; i++) {
      final s = demoScores[i];
      await _db.from('check_ins').insert({
        'relationship_id': relationshipId,
        'user_id': userId,
        'ts': now
            .subtract(Duration(days: demoScores.length - i))
            .toIso8601String(),
        'structured_report': {'seeded': true},
        'score': s,
        'band': s >= 66 ? 'steady' : 'keep_an_eye',
        'flags': <String>[],
      });
    }
  }

  Future<void> pushSharedUpdate({
    required String relationshipId,
    required String? toUser,
    required String message,
    required int attachedScore,
    required String bandId,
  }) async {
    await _db.from('shared_updates').insert({
      'relationship_id': relationshipId,
      'from_user': userId,
      'to_user': toUser,
      'message': message,
      'attached_score': attachedScore,
      'band': bandId,
    });
  }

  /// The other member's id in a relationship row (may be null if unpaired).
  String? partnerId(Map<String, dynamic> relationship) {
    final a = relationship['member_a'] as String?;
    final b = relationship['member_b'] as String?;
    return a == userId ? b : a;
  }

  /// Realtime stream of shared updates addressed to me, newest first.
  Stream<List<Map<String, dynamic>>> sharedUpdatesStream(
      String relationshipId) {
    return _db
        .from('shared_updates')
        .stream(primaryKey: ['id'])
        .eq('relationship_id', relationshipId)
        .order('created_at')
        .map((rows) => rows
            .where((r) => r['from_user'] != userId) // partner's updates only
            .toList()
            .reversed
            .toList()
            .cast<Map<String, dynamic>>());
  }

  /// Partner's recent scores (oldest -> newest) for the trend summary.
  Future<List<int>> partnerScoreHistory(String relationshipId) async {
    final rel = await currentRelationship();
    final partner = rel == null ? null : partnerId(rel);
    if (partner == null) return [];
    final rows = await _db
        .from('check_ins')
        .select('score, ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', partner)
        .order('ts', ascending: true);
    return [for (final r in rows as List) (r['score'] as num).toInt()];
  }

  /// Days since the partner's most recent check-in (0 if today, 99 if never).
  Future<int> partnerMissedDays(String relationshipId) async {
    final rel = await currentRelationship();
    final partner = rel == null ? null : partnerId(rel);
    if (partner == null) return 0;
    final rows = await _db
        .from('check_ins')
        .select('ts')
        .eq('relationship_id', relationshipId)
        .eq('user_id', partner)
        .order('ts', ascending: false)
        .limit(1);
    if ((rows as List).isEmpty) return 99;
    final last = DateTime.parse(rows.first['ts'] as String);
    return DateTime.now().difference(last).inDays;
  }
}
