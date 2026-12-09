/// Weekly AI meal allowance settings returned by Firebase
class AIMealWeeklyConfig {
  final bool weeklyLimitEnabled;
  final int? weeklyLimit;

  /// Stores the configured limit when weekly enforcement is enabled
  const AIMealWeeklyConfig.enabled(int limit) : weeklyLimitEnabled = true, weeklyLimit = limit;

  /// Represents disabled weekly enforcement without a limit
  const AIMealWeeklyConfig.disabled() : weeklyLimitEnabled = false, weeklyLimit = null;

  /// Parses the callable response and requires a valid limit when enforcement is enabled
  factory AIMealWeeklyConfig.fromMap(Map<Object?, Object?> map) => switch (map) {
    {'weeklyLimitEnabled': false} => const AIMealWeeklyConfig.disabled(),
    {'weeklyLimitEnabled': true, 'weeklyLimit': final int limit} when limit >= 0 => AIMealWeeklyConfig.enabled(limit),
    _ => throw const FormatException('Invalid AI meal weekly limit settings'),
  };
}
