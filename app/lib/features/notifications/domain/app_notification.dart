class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    this.body,
    this.data = const {},
    this.readAt,
    required this.createdAt,
  });
  final String id;
  final String type;
  final String title;
  final String? body;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime createdAt;

  bool get isRead => readAt != null;

  factory AppNotification.fromMap(Map<String, dynamic> m) => AppNotification(
        id: m['id'] as String,
        type: m['type'] as String,
        title: m['title'] as String,
        body: m['body'] as String?,
        data: (m['data'] as Map?)?.cast<String, dynamic>() ?? const {},
        readAt: m['read_at'] == null ? null : DateTime.parse(m['read_at'] as String),
        createdAt: DateTime.parse(m['created_at'] as String),
      );
}

abstract interface class NotificationsRepository {
  Future<List<AppNotification>> list({int limit = 50});
  Future<int> unreadCount();
  Future<void> markRead(String id);
  Future<void> markAllRead();
}
