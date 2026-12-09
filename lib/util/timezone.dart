import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

const appTimezone = 'Europe/Zagreb';

final appLocation = loadAppLocation();

/// Loads the IANA rules for Zagreb, including daylight-saving transitions
tz.Location loadAppLocation() {
  tz_data.initializeTimeZones();
  return tz.getLocation(appTimezone);
}

/// Returns the current time in Zagreb
DateTime appNow() => tz.TZDateTime.now(appLocation);

/// Shows an existing instant on the Zagreb calendar
DateTime inAppTimezone(DateTime instant) => tz.TZDateTime.from(instant, appLocation);

/// Creates an instant from Zagreb calendar and clock values
DateTime appDateTime(int year, [int month = 1, int day = 1, int hour = 0, int minute = 0]) => tz.TZDateTime(appLocation, year, month, day, hour, minute);

/// Creates Zagreb midnight from calendar fields, including date picker selections
DateTime appDateOnly(DateTime date) => appDateTime(date.year, date.month, date.day);
