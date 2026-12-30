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
