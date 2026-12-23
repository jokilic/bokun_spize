import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/timezone.dart';
import '../localized_value.dart';

class DailySummary {
  final String id;
  final DateTime dayBeingSummarized;
  final DateTime summaryAt;
  final String timezone;
  final LocalizedText notification;
  final String methodOfCreation;

  const DailySummary({
    required this.id,
    required this.dayBeingSummarized,
    required this.summaryAt,
    required this.timezone,
    required this.notification,
    required this.methodOfCreation,
  });

  factory DailySummary.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) {
    final dayBeingSummarized = map['dayBeingSummarized'];
    final summaryAt = map['summaryAt'];
    final notification = map['notification'];
    final timezone = resolveTimezone(map['timezone']).name;

    return DailySummary(
      id: id,
      dayBeingSummarized: switch (dayBeingSummarized) {
        final Timestamp value => inTimezone(value.toDate(), timezone),
        final DateTime value => inTimezone(value, timezone),
        final String value => inTimezone(DateTime.parse(value), timezone),
        _ => throw FormatException(
          'Invalid DailySummary dayBeingSummarized: $dayBeingSummarized',
        ),
      },
      summaryAt: switch (summaryAt) {
        final Timestamp value => inTimezone(value.toDate(), timezone),
        final DateTime value => inTimezone(value, timezone),
        final String value => inTimezone(DateTime.parse(value), timezone),
        _ => throw FormatException(
          'Invalid DailySummary summaryAt: $summaryAt',
        ),
      },
      timezone: timezone,
      notification: parseNotification(notification),
      methodOfCreation: map['methodOfCreation'] as String? ?? '--',
    );
  }

  /// Falls back to the available translation for older summaries
  static LocalizedText parseNotification(Object? value) {
    final data = value is Map ? value : const {};
    final fallback = data['en'] ?? data.values.firstOrNull ?? '';
    return LocalizedText(
      en: fallback.toString(),
      hr: (data['hr'] ?? fallback).toString(),
    );
  }

  /// Reads the summary in the requested language
  String notificationForLanguage(String languageCode) => notification.forLanguage(languageCode);

  @override
  String toString() =>
      'DailySummary(id: $id, dayBeingSummarized: $dayBeingSummarized, summaryAt: $summaryAt, timezone: $timezone, notification: $notification, methodOfCreation: $methodOfCreation)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DailySummary &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          dayBeingSummarized == other.dayBeingSummarized &&
          summaryAt == other.summaryAt &&
          timezone == other.timezone &&
          notification == other.notification &&
          methodOfCreation == other.methodOfCreation;

  @override
  int get hashCode => id.hashCode ^ dayBeingSummarized.hashCode ^ summaryAt.hashCode ^ timezone.hashCode ^ notification.hashCode ^ methodOfCreation.hashCode;
}
