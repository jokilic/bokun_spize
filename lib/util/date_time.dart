import 'package:easy_localization/easy_localization.dart';

import 'typedefs.dart';

/// Names a single reference date or distinguishes consecutive days from sparse history
String getComparisonLabel({
  required DailyComparison comparison,
  required String languageCode,
}) {
  if (comparison.recordedDays == 1) {
    if (comparison.calendarDays == 1) {
      return 'vsPreviousDay'.tr();
    }

    final date = getDateString(
      date: comparison.oldestDate,
      dateFormat: 'd MMM',
      languageCode: languageCode,
      useTodayYesterdayTomorrow: false,
      includeYearIfNotCurrentYear: true,
    );

    return 'vsDate'.tr(
      args: [date],
    );
  }

  final key = comparison.recordedDays == comparison.calendarDays ? 'vsDayAverage' : 'vsRecordedDaysAverage';

  return key.tr(
    args: ['${comparison.recordedDays}'],
  );
}

/// Caps the history range available to free users
const maxFreeCalendarDays = 7;

/// Allows fixed history ranges up to the free limit
bool isFreeCalendarRange({
  required int days,
  required int freeLimit,
}) => days > 0 && days <= freeLimit;

/// Apply the free limit without overwriting a saved premium range
int effectiveCalendarDays({
  required int savedDays,
  required bool isPlus,
  required int freeLimit,
}) =>
    isPlus ||
        isFreeCalendarRange(
          days: savedDays,
          freeLimit: freeLimit,
        )
    ? savedDays
    : freeLimit;

/// Rounds a date and time up to the next five-minute interval
DateTime roundUpToFiveMinuteInterval(DateTime dateTime) {
  final minutesToAdd = (5 - dateTime.minute % 5) % 5;

  return DateTime(
    dateTime.year,
    dateTime.month,
    dateTime.day,
    dateTime.hour,
    dateTime.minute + minutesToAdd,
  );
}

String getDateString({
  required DateTime date,
  required String dateFormat,
  required String languageCode,
  bool useTodayYesterdayTomorrow = true,
  bool lowercaseTodayYesterdayTomorrow = false,
  bool includeYearIfNotCurrentYear = false,
}) {
  final now = DateTime.now();

  final today = DateTime.utc(now.year, now.month, now.day);
  final providedDate = DateTime.utc(date.year, date.month, date.day);

  final dayDifference = providedDate.difference(today).inDays;

  if (useTodayYesterdayTomorrow && (!includeYearIfNotCurrentYear || date.year == now.year)) {
    String? relativeDate;

    if (dayDifference == 0) {
      relativeDate = 'today'.tr();
    } else if (dayDifference == -1) {
      relativeDate = 'yesterday'.tr();
    } else if (dayDifference == 1) {
      relativeDate = 'tomorrow'.tr();
    }

    if (relativeDate != null) {
      return lowercaseTodayYesterdayTomorrow ? relativeDate.toLowerCase() : relativeDate;
    }
  }

  final resolvedDateFormat = includeYearIfNotCurrentYear && date.year != now.year ? '$dateFormat yyyy' : dateFormat;

  return DateFormat(
    resolvedDateFormat,
    languageCode,
  ).format(date);
}

/// Returns proper [DateTime] from passed `mealDate` and `mealTime`
DateTime? getMealDateTime({
  required DateTime? mealDate,
  required DateTime? mealTime,
}) {
  final day = mealDate?.day;
  final month = mealDate?.month;
  final year = mealDate?.year;
  final hour = mealTime?.hour;
  final minute = mealTime?.minute;

  if (day != null && month != null && year != null && hour != null && minute != null) {
    return DateTime(year, month, day, hour, minute);
  }

  return null;
}
