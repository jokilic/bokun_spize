import 'package:package_info_plus/package_info_plus.dart';

import 'crashlytics.dart';

/// Return app version number
Future<String?> getAppVersion() async => (await getAppPackageInfo())?.version;

/// Read version and build metadata from the platform
Future<PackageInfo?> getAppPackageInfo() async {
  try {
    return await PackageInfo.fromPlatform();
  } catch (error, stackTrace) {
    reportHandledError(
      error: error,
      stackTrace: stackTrace,
      reason: 'app_version',
    );

    return null;
  }
}

/// Compare numeric release components and allow access when metadata is unavailable
bool requiresAppUpdate(String? installed, String? minimum) {
  if (installed == null || minimum == null) {
    return false;
  }

  final current = installed.split('+').first.split('.');
  final requiredVersion = minimum.split('.');
  if (current.length != 3 || requiredVersion.length != 3) {
    return false;
  }

  var comparison = 0;
  for (var index = 0; index < 3; index++) {
    final actual = int.tryParse(current[index], radix: 10);
    final requiredPart = int.tryParse(requiredVersion[index], radix: 10);
    if (actual == null || requiredPart == null || actual < 0 || requiredPart < 0) {
      return false;
    }
    if (comparison == 0) {
      comparison = actual.compareTo(requiredPart);
    }
  }
  return comparison < 0;
}
