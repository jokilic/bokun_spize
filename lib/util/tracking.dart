import 'package:get_it/get_it.dart';

import '../services/analytics_service.dart';
import 'analytics.dart';

export 'analytics.dart';

/// Send a fixed event without blocking the interaction or requiring Firebase during startup
void track(
  AnalyticsEvent event, {
  Map<String, Object>? parameters,
}) {
  final analytics = GetIt.instance.maybeGet<AnalyticsService>();

  if (analytics != null) {
    analytics.record(
      event,
      parameters: parameters,
    );
  }
}
