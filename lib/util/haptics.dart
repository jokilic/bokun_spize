import 'dart:async';

import 'package:flutter/services.dart';

/// Triggers a light impact immediately and runs the optional action without waiting for the vibration
void withLightImpact([VoidCallback? action]) {
  unawaited(HapticFeedback.lightImpact());
  action?.call();
}
