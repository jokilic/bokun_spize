import 'dart:developer';

import 'package:firebase_analytics/firebase_analytics.dart';

import '../util/analytics.dart';

class AnalyticsService {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseAnalytics analytics;

  AnalyticsService({
    required this.analytics,
  });

  ///
  /// METHODS
  ///

  /// Send the event to Firebase without letting delivery failures interrupt the caller
  Future<void> record(
    AnalyticsEvent event, {
    Map<String, Object>? parameters,
  }) async {
    try {
      await analytics.logEvent(
        name: event.eventName,
        parameters: parameters,
      );
    } catch (error) {
      log(
        'Sending analytics event failed',
        error: error.runtimeType,
      );
    }
  }
}
