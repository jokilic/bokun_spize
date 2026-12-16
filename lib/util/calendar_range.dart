/// Counts newest-first entries within the selected calendar days, including the latest date
int countEntriesInRange<T>({
  required List<T> entries,
  required DateTime Function(T) dateOf,
  required int? calendarDays,
}) {
  if (entries.isEmpty || calendarDays == null) {
    return entries.length;
  }

  /// Compare calendar dates independently of daylight saving changes
  final latest = dateOf(entries.first);
  final start = DateTime.utc(latest.year, latest.month, latest.day - calendarDays + 1);

  for (var index = 0; index < entries.length; index++) {
    final date = dateOf(entries[index]);
    if (DateTime.utc(date.year, date.month, date.day).isBefore(start)) {
      return index;
    }
  }

  return entries.length;
}
