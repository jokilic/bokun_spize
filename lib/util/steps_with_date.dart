import 'dart:core';

import 'package:easy_localization/easy_localization.dart';

import '../models/steps_with_date/steps_with_date.dart';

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

  if (calendarDays == allWalksCalendarDays) {
    return sortedStepsWithDate.reversed.toList();
  }

  final latestDateTime = sortedStepsWithDate.firstOrNull?.dateTime;
  final latestDate = latestDateTime == null
      ? null
      : DateTime.utc(
          latestDateTime.year,
          latestDateTime.month,
          latestDateTime.day,
        );

  return sortedStepsWithDate
      .where((stepWithDate) {
        if (latestDate == null) {
          return false;
        }

        final dateTime = stepWithDate.dateTime;
        final date = DateTime.utc(
          dateTime.year,
          dateTime.month,
          dateTime.day,
        );
        final differenceInDays = latestDate.difference(date).inDays;

        return differenceInDays >= 0 && differenceInDays < calendarDays;
      })
      .toList()
      .reversed
      .toList();
}
