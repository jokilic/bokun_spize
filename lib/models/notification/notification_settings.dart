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
    weighReminderTime: dateTimeInTimezone(timezone, 2020, 1, 1, 9),
    dailySummaryEnabled: false,
    dailySummaryTime: dateTimeInTimezone(timezone, 2020, 1, 1, 8),
    announcementsEnabled: false,
    timezone: timezone,
    locale: locale,
  );

  factory NotificationSettings.fromMap(Map<String, dynamic> map) {
    final timezone = resolveTimezone(map['timezone']).name;

    return NotificationSettings(
      weighReminderEnabled: map['weighReminderEnabled'] as bool? ?? false,
      weighReminderTime: readReminderTime(map['weighReminderTime'], timezone, 9),
      dailySummaryEnabled: map['dailySummaryEnabled'] as bool? ?? false,
      dailySummaryTime: readReminderTime(map['dailySummaryTime'], timezone, 8),
      announcementsEnabled: map['announcementsEnabled'] as bool? ?? false,
      timezone: timezone,
      locale: map['locale'] as String? ?? 'hr',
    );
  }

  /// Reads the time-of-day in the timezone that was saved with the preference
  static DateTime readReminderTime(Object? value, String timezone, int fallbackHour) => switch (value) {
    final Timestamp timestamp => inTimezone(timestamp.toDate(), timezone),
    final DateTime date => inTimezone(date, timezone),
    _ => dateTimeInTimezone(timezone, 2020, 1, 1, fallbackHour),
  };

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
    'weighReminderTime': Timestamp.fromDate(dateTimeInTimezone(timezone, 2020, 1, 1, weighReminderTime.hour, weighReminderTime.minute)),
    'dailySummaryEnabled': dailySummaryEnabled,
    'dailySummaryTime': Timestamp.fromDate(dateTimeInTimezone(timezone, 2020, 1, 1, dailySummaryTime.hour, dailySummaryTime.minute)),
    'announcementsEnabled': announcementsEnabled,
    'timezone': timezone,
    'locale': locale,
  };
}
