import 'dart:core';

import 'package:easy_localization/easy_localization.dart';

import '../models/steps_with_date/steps_with_date.dart';
import 'calendar_range.dart';

/// Stores the unbounded walks range alongside the fixed day counts
const allWalksCalendarDays = 0;

/// Formats both fixed ranges and the All range for the graph menu
String getCalendarDaysLabel(int days) => days == allWalksCalendarDays
    ? 'allCalendarDays'.tr()
    : 'calendarDays'.tr(
        args: ['$days'],
      );

/// Gets step totals in chart order for the selected range
List<StepsWithDate> getStepsWithDateForGraph({
  required List<StepsWithDate> stepsWithDate,
  required int calendarDays,
}) {
  final sortedStepsWithDate = [...stepsWithDate]
    ..sort(
      (a, b) => b.dateTime.compareTo(a.dateTime),
    );

  final visibleCount = countEntriesInRange(
    entries: sortedStepsWithDate,
    dateOf: (entry) => entry.dateTime,
    calendarDays: calendarDays == allWalksCalendarDays ? null : calendarDays,
  );

  return sortedStepsWithDate.take(visibleCount).toList().reversed.toList();
}
