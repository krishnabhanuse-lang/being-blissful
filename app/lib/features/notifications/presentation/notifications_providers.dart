import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/supabase_notifications_repository.dart';
import '../domain/app_notification.dart';

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
    (ref) => SupabaseNotificationsRepository(ref.watch(supabaseClientProvider)));

final unreadNotificationsProvider = FutureProvider<int>((ref) async {
  if (ref.watch(authUserIdProvider).valueOrNull == null) return 0;
  return ref.watch(notificationsRepositoryProvider).unreadCount();
});

final notificationsListProvider = FutureProvider.autoDispose<List<AppNotification>>(
    (ref) => ref.watch(notificationsRepositoryProvider).list());
