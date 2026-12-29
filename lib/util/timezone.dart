import 'dart:developer';

import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'crashlytics.dart';

const defaultTimezone = 'Europe/Zagreb';

final defaultLocation = loadDefaultLocation();

/// Loads the IANA database and resolves the default location
tz.Location loadDefaultLocation() {
  tz_data.initializeTimeZones();
  return tz.getLocation(defaultTimezone);
}

/// Resolves an IANA identifier or returns Zagreb when it is unavailable
tz.Location resolveTimezone(Object? identifier) {
  final fallback = defaultLocation;
  if (identifier is! String || identifier == defaultTimezone) {
    return fallback;
  }

  try {
    return tz.getLocation(identifier);
  } on tz.LocationNotFoundException {
    return fallback;
  }
}

/// Reads the device timezone and keeps the saved timezone if the lookup fails
Future<String> getLocalTimezoneIdentifier({String fallback = defaultTimezone}) async {
  final fallbackLocation = resolveTimezone(fallback);
  try {
    final timezone = await FlutterTimezone.getLocalTimezone();
    return tz.getLocation(timezone.identifier).name;
  } catch (error, stackTrace) {
    reportHandledError(
      error: error,
      stackTrace: stackTrace,
      reason: 'timezone',
    );

    log('Reading local timezone failed', error: error);
  }
  return fallbackLocation.name;
}

/// Converts an instant into the specified calendar timezone
DateTime inTimezone(DateTime instant, String timezone) => tz.TZDateTime.from(instant, resolveTimezone(timezone));

/// Creates an instant from calendar and clock values in the specified timezone
DateTime dateTimeInTimezone(String timezone, int year, [int month = 1, int day = 1, int hour = 0, int minute = 0]) =>
    tz.TZDateTime(resolveTimezone(timezone), year, month, day, hour, minute);
