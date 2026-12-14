import 'dart:core';

import 'package:easy_localization/easy_localization.dart';

import '../models/steps_with_date/steps_with_date.dart';

/// Stores the unbounded walks range alongside the fixed day counts
const allWalksCalendarDays = 0;

/// Caps the walks graph history available to free users
const maxFreeWalksCalendarDays = 7;

/// Allows fixed ranges up to the free limit
bool isFreeWalksCalendarRange(int days) => days > allWalksCalendarDays && days <= maxFreeWalksCalendarDays;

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

/// Gets earlier step totals within the selected calendar-date range
List<StepsWithDate> getPreviousStepsWithinDays({
  required List<StepsWithDate> stepsWithDate,
  required int calendarDays,
}) {
  if (stepsWithDate.isEmpty || calendarDays < allWalksCalendarDays) {
    return [];
  }

  final sortedStepsWithDate = [...stepsWithDate]
    ..sort(
      (a, b) => b.dateTime.compareTo(a.dateTime),
    );
  final currentDateTime = sortedStepsWithDate.first.dateTime;
  final currentDate = DateTime.utc(
    currentDateTime.year,
    currentDateTime.month,
    currentDateTime.day,
  );

  return sortedStepsWithDate.where((stepWithDate) {
    final dateTime = stepWithDate.dateTime;
    final date = DateTime.utc(dateTime.year, dateTime.month, dateTime.day);
    final differenceInDays = currentDate.difference(date).inDays;

    return differenceInDays >= 1 && (calendarDays == allWalksCalendarDays || differenceInDays <= calendarDays);
  }).toList();
}

/// Compares the latest step total with the average from previous calendar days
double? getStepsChange({
  required List<StepsWithDate> stepsWithDate,
  required int? latestSteps,
  required int calendarDays,
}) {
  final previousSteps = getPreviousStepsWithinDays(
    stepsWithDate: stepsWithDate,
    calendarDays: calendarDays,
  );

  return previousSteps.isNotEmpty && latestSteps != null
      ? latestSteps -
            previousSteps.fold<double>(
                  0,
                  (sum, stepWithDate) => sum + stepWithDate.steps,
                ) /
                previousSteps.length
      : null;
}

/// Gets the calendar-day span covered by the step totals used for the change
int? getStepsChangeWithinDays({
  required List<StepsWithDate> stepsWithDate,
  required int calendarDays,
}) {
  final previousSteps = getPreviousStepsWithinDays(
    stepsWithDate: stepsWithDate,
    calendarDays: calendarDays,
  );

  if (previousSteps.isEmpty) {
    return null;
  }

  final latestStepWithDate = stepsWithDate.reduce(
    (a, b) => a.dateTime.isAfter(b.dateTime) ? a : b,
  );
  final currentDate = DateTime.utc(
    latestStepWithDate.dateTime.year,
    latestStepWithDate.dateTime.month,
    latestStepWithDate.dateTime.day,
  );
  final oldestComparedDate = previousSteps
      .map(
        (stepWithDate) => DateTime.utc(
          stepWithDate.dateTime.year,
          stepWithDate.dateTime.month,
          stepWithDate.dateTime.day,
        ),
      )
      .reduce((a, b) => a.isBefore(b) ? a : b);

  return currentDate.difference(oldestComparedDate).inDays;
}
