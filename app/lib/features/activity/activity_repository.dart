import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/supabase/supabase_providers.dart';

/// Reports student actions the server can't see on its own (opening a course, starting checkout…).
/// Enrollment, lessons, payments, posts etc. are recorded by database triggers.
abstract interface class ActivityRepository {
  /// Fire-and-forget: never throws.
  Future<void> log(String event, {String? entityType, String? entityId, Map<String, Object?> meta = const {}});
}

class SupabaseActivityRepository implements ActivityRepository {
  SupabaseActivityRepository(this._client);
  final SupabaseClient _client;

  @override
  Future<void> log(String event, {String? entityType, String? entityId, Map<String, Object?> meta = const {}}) async {
    try {
      await _client.rpc('log_activity', params: {
        'p_event': event,
        'p_entity_type': entityType,
        'p_entity_id': entityId,
        'p_meta': meta,
      });
    } catch (_) {
      // Tracking must never break the app.
    }
  }
}

class NoopActivityRepository implements ActivityRepository {
  const NoopActivityRepository();
  @override
  Future<void> log(String event, {String? entityType, String? entityId, Map<String, Object?> meta = const {}}) async {}
}

final activityRepositoryProvider =
    Provider<ActivityRepository>((ref) => SupabaseActivityRepository(ref.watch(supabaseClientProvider)));
