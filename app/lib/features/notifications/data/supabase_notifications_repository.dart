import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/app_exception.dart';
import '../domain/app_notification.dart';

class SupabaseNotificationsRepository implements NotificationsRepository {
  SupabaseNotificationsRepository(this._db);
  final SupabaseClient _db;

  String get _uid => _db.auth.currentUser!.id;

  @override
  Future<List<AppNotification>> list({int limit = 50}) async {
    try {
      final rows = await _db
          .from('notifications')
          .select('id, type, title, body, data, read_at, created_at')
          .eq('user_id', _uid)
          .order('created_at', ascending: false)
          .limit(limit);
      return rows.map(AppNotification.fromMap).toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<int> unreadCount() async {
    try {
      return await _db
          .from('notifications')
          .count(CountOption.exact)
          .eq('user_id', _uid)
          .isFilter('read_at', null);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> markRead(String id) async {
    try {
      await _db
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  @override
  Future<void> markAllRead() async {
    try {
      await _db
          .from('notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', _uid)
          .isFilter('read_at', null);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}
