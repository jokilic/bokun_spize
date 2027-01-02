enum AIMealAccessError implements Exception {
  subscriptionRequired,
  unavailable;

  /// Recognizes subscription failures only for the matching callable error code
  static AIMealAccessError? tryParse(String code, Object? details) => switch ((code, details)) {
    ('permission-denied', {'reason': 'subscription-required'}) => subscriptionRequired,
    ('unavailable', {'reason': 'subscription-unavailable'}) => unavailable,
    _ => null,
  };
}

class AIMealQuotaError implements Exception {
  final DateTime retryAt;
  final int? cooldownMinutes;

  const AIMealQuotaError({
    required this.retryAt,
    this.cooldownMinutes,
  });

  static AIMealQuotaError? tryParse(Object? details) {
    const maxDateTimeMillis = 8640000000000000;

    if (details case {'reason': 'rate-limited', 'retryAtMillis': final num millis} when millis.isFinite && millis > 0 && millis <= maxDateTimeMillis && millis % 1 == 0) {
      final cooldownMinutes = switch (details) {
        {'code': 'INVALID_INPUT_COOLDOWN', 'remainingMinutes': final int minutes} when minutes > 0 => minutes,
        _ => null,
      };

      return AIMealQuotaError(
        cooldownMinutes: cooldownMinutes,
        retryAt: DateTime.fromMillisecondsSinceEpoch(
          millis.toInt(),
          isUtc: true,
        ),
      );
    }

    return null;
  }
}
