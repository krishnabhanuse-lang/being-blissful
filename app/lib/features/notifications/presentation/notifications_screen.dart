import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/async_value_view.dart';
import '../../../core/widgets/empty_state.dart';
import '../domain/app_notification.dart';
import 'notifications_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static IconData iconFor(String type) => switch (type) {
        'enrollment' => Icons.school,
        'purchase_update' => Icons.receipt_long,
        'new_lesson' => Icons.play_circle_outline,
        'workshop' => Icons.event,
        'announcement' => Icons.campaign_outlined,
        'message' => Icons.chat_bubble_outline,
        _ => Icons.notifications_outlined,
      };

  /// Deep link target for a notification, if any.
  static String? targetFor(AppNotification n) => switch (n.type) {
        'enrollment' || 'new_lesson' || 'purchase_update' => Routes.courses,
        'workshop' => Routes.workshops,
        'message' => Routes.messages,
        'announcement' => Routes.community,
        _ => null,
      };

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(unreadNotificationsProvider);
    return ref.refresh(notificationsListProvider.future).then((_) {});
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(notificationsListProvider);
    final repo = ref.read(notificationsRepositoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            key: const Key('markAllRead'),
            onPressed: () async {
              await repo.markAllRead();
              await _refresh(ref);
            },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: AsyncValueView<List<AppNotification>>(
        value: list,
        onRetry: () => ref.invalidate(notificationsListProvider),
        data: (items) => items.isEmpty
            ? const EmptyState(
                icon: Icons.notifications_none,
                title: 'You\'re all caught up',
                message: 'Enrollment updates, new lessons and workshop reminders will appear here.')
            : RefreshIndicator(
                onRefresh: () => _refresh(ref),
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.deepInk),
                  itemBuilder: (context, i) {
                    final n = items[i];
                    return ListTile(
                      tileColor: n.isRead ? null : AppColors.royalGold.withValues(alpha: 0.06),
                      leading: CircleAvatar(
                        backgroundColor: AppColors.deepInk,
                        child: Icon(iconFor(n.type), color: AppColors.royalGold),
                      ),
                      title: Text(n.title,
                          style: TextStyle(fontWeight: n.isRead ? FontWeight.normal : FontWeight.w600)),
                      subtitle: Text([if (n.body != null) n.body!, Fmt.ago(n.createdAt)].join('\n'),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.mistGrey)),
                      isThreeLine: n.body != null,
                      trailing: n.isRead
                          ? null
                          : const CircleAvatar(radius: 4, backgroundColor: AppColors.royalGold),
                      onTap: () async {
                        if (!n.isRead) {
                          await repo.markRead(n.id);
                          await _refresh(ref);
                        }
                        final target = targetFor(n);
                        if (target != null && context.mounted) context.go(target);
                      },
                    );
                  },
                ),
              ),
      ),
    );
  }
}
