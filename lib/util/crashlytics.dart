import 'dart:developer';

import 'package:get_it/get_it.dart';

import '../services/crashlytics_service.dart';

/// Send a handled error with safe diagnostics when Crashlytics is registered
/// A feature filter returns null to skip an expected error or a list of extra details
/// Local logging remains independent of filtering and Crashlytics availability
void reportHandledError({
  required Object error,
  required StackTrace stackTrace,
  required String reason,
  Iterable<String> information = const [],
  Iterable<String>? Function(Object error)? filter,
  bool logLocally = false,
}) {
  if (logLocally) {
    log(
      reason,
      error: error,
    );
  }

  final details = filter == null ? const <String>[] : filter(error);
  if (details == null) {
    return;
  }

  final crashlytics = GetIt.instance.maybeGet<CrashlyticsService>();

  if (crashlytics != null) {
    crashlytics.recordNonFatalError(
      error: error,
      stackTrace: stackTrace,
      reason: reason,
      information: [
        ...information,
        ...details,
      ],
    );
  }
}
