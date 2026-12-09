/// Learning (LMS) preferences, stored in profiles.settings.
class StudentSettings {
  const StudentSettings({
    this.autoplayNext = true,
    this.playbackSpeed = 1.0,
    this.notifyCourses = true,
    this.notifyWorkshops = true,
    this.notifyCommunity = true,
    this.notifyMessages = true,
    this.dailyReminder = false,
  });

  final bool autoplayNext;
  final double playbackSpeed;
  final bool notifyCourses;
  final bool notifyWorkshops;
  final bool notifyCommunity;
  final bool notifyMessages;
  final bool dailyReminder;

  static const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];

  factory StudentSettings.fromMap(Map<String, dynamic>? m) {
    m ??= const {};
    final speed = (m['playback_speed'] as num?)?.toDouble() ?? 1.0;
    return StudentSettings(
      autoplayNext: m['autoplay_next'] as bool? ?? true,
      playbackSpeed: speeds.contains(speed) ? speed : 1.0,
      notifyCourses: m['notify_courses'] as bool? ?? true,
      notifyWorkshops: m['notify_workshops'] as bool? ?? true,
      notifyCommunity: m['notify_community'] as bool? ?? true,
      notifyMessages: m['notify_messages'] as bool? ?? true,
      dailyReminder: m['daily_reminder'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() => {
        'autoplay_next': autoplayNext,
        'playback_speed': playbackSpeed,
        'notify_courses': notifyCourses,
        'notify_workshops': notifyWorkshops,
        'notify_community': notifyCommunity,
        'notify_messages': notifyMessages,
        'daily_reminder': dailyReminder,
      };

  StudentSettings copyWith({
    bool? autoplayNext,
    double? playbackSpeed,
    bool? notifyCourses,
    bool? notifyWorkshops,
    bool? notifyCommunity,
    bool? notifyMessages,
    bool? dailyReminder,
  }) =>
      StudentSettings(
        autoplayNext: autoplayNext ?? this.autoplayNext,
        playbackSpeed: playbackSpeed ?? this.playbackSpeed,
        notifyCourses: notifyCourses ?? this.notifyCourses,
        notifyWorkshops: notifyWorkshops ?? this.notifyWorkshops,
        notifyCommunity: notifyCommunity ?? this.notifyCommunity,
        notifyMessages: notifyMessages ?? this.notifyMessages,
        dailyReminder: dailyReminder ?? this.dailyReminder,
      );
}
