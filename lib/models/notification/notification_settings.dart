import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/timezone.dart';

class NotificationSettings {
  final bool weighReminderEnabled;
  final DateTime weighReminderTime;
  final bool dailySummaryEnabled;
  final DateTime dailySummaryTime;
  final bool announcementsEnabled;
  final String timezone;
  final String locale;

  const NotificationSettings({
    required this.weighReminderEnabled,
    required this.weighReminderTime,
    required this.dailySummaryEnabled,
    required this.dailySummaryTime,
    required this.announcementsEnabled,
    required this.timezone,
    required this.locale,
  });

  factory NotificationSettings.defaults({
    required String timezone,
    required String locale,
  }) => NotificationSettings(
    weighReminderEnabled: false,
    weighReminderTime: appDateTime(2020, 1, 1, 9),
    dailySummaryEnabled: false,
    dailySummaryTime: appDateTime(2020, 1, 1, 8),
    announcementsEnabled: false,
    timezone: timezone,
    locale: locale,
  );

  factory NotificationSettings.fromMap(Map<String, dynamic> map) {
    final weighReminderTime = switch (map['weighReminderTime']) {
      final Timestamp value => inAppTimezone(value.toDate()),
      final DateTime value => inAppTimezone(value),
      _ => appDateTime(2020, 1, 1, 9),
    };
    final dailySummaryTime = switch (map['dailySummaryTime']) {
      final Timestamp value => inAppTimezone(value.toDate()),
      final DateTime value => inAppTimezone(value),
      _ => appDateTime(2020, 1, 1, 8),
    };

    return NotificationSettings(
      weighReminderEnabled: map['weighReminderEnabled'] as bool? ?? false,
      weighReminderTime: appDateTime(
        2020,
        1,
        1,
        weighReminderTime.hour,
        weighReminderTime.minute,
      ),
      dailySummaryEnabled: map['dailySummaryEnabled'] as bool? ?? false,
      dailySummaryTime: appDateTime(
        2020,
        1,
        1,
        dailySummaryTime.hour,
        dailySummaryTime.minute,
      ),
      announcementsEnabled: map['announcementsEnabled'] as bool? ?? false,
      timezone: map['timezone'] as String? ?? appTimezone,
      locale: map['locale'] as String? ?? 'hr',
    );
  }

  NotificationSettings copyWith({
    bool? weighReminderEnabled,
    DateTime? weighReminderTime,
    bool? dailySummaryEnabled,
    DateTime? dailySummaryTime,
    bool? announcementsEnabled,
    String? timezone,
    String? locale,
  }) => NotificationSettings(
    weighReminderEnabled: weighReminderEnabled ?? this.weighReminderEnabled,
    weighReminderTime: weighReminderTime ?? this.weighReminderTime,
    dailySummaryEnabled: dailySummaryEnabled ?? this.dailySummaryEnabled,
    dailySummaryTime: dailySummaryTime ?? this.dailySummaryTime,
    announcementsEnabled: announcementsEnabled ?? this.announcementsEnabled,
    timezone: timezone ?? this.timezone,
    locale: locale ?? this.locale,
  );

  Map<String, dynamic> toMap() => {
    'weighReminderEnabled': weighReminderEnabled,
    'weighReminderTime': Timestamp.fromDate(appDateTime(2020, 1, 1, weighReminderTime.hour, weighReminderTime.minute)),
    'dailySummaryEnabled': dailySummaryEnabled,
    'dailySummaryTime': Timestamp.fromDate(appDateTime(2020, 1, 1, dailySummaryTime.hour, dailySummaryTime.minute)),
    'announcementsEnabled': announcementsEnabled,
    'timezone': appTimezone,
    'locale': locale,
  };
}
