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
    return (rows as List).isEmpty ? null : rows.first as Map<String, dynamic>;
  }
}
