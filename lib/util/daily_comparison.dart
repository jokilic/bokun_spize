import 'typedefs.dart';

/// Uses calendar fields to keep day distances independent of daylight saving
DateTime calendarDate(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
);

/// Compares the first value in newest-first history with equally weighted daily means
/// Falls back to the last reading on an earlier day when the range has no data
/// A null range includes all earlier dates
DailyComparison? getDailyComparison({
  required Iterable<({DateTime date, num value})> history,
  required int? calendarDays,
}) {
  final entries = history.iterator;
  if (!entries.moveNext()) {
    return null;
  }

  final latest = entries.current;
  final targetDate = calendarDate(latest.date);
  final totals = <DateTime, ({double sum, int count})>{};

  while (entries.moveNext()) {
    final entry = entries.current;
    final date = calendarDate(entry.date);
    final daysAgo = targetDate.difference(date).inDays;

    if (calendarDays != null && daysAgo > calendarDays) {
      if (totals.isEmpty) {
        return (
          change: (latest.value - entry.value).toDouble(),
          recordedDays: 1,
          calendarDays: daysAgo,
          oldestDate: date,
        );
      }
      break;
    }
    if (daysAgo <= 0) {
      continue;
    }

    final total = totals[date] ?? (sum: 0.0, count: 0);
    totals[date] = (
      sum: total.sum + entry.value,
      count: total.count + 1,
    );
  }

  if (totals.isEmpty) {
    return null;
  }

  final oldestDate = totals.keys.last;
  final sumOfMeans = totals.values.fold<double>(
    0,
    (sum, day) => sum + day.sum / day.count,
  );

  return (
    change: latest.value - sumOfMeans / totals.length,
    recordedDays: totals.length,
    calendarDays: targetDate.difference(oldestDate).inDays,
    oldestDate: oldestDate,
  );
}
