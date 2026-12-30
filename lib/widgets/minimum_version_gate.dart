import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:watch_it/watch_it.dart';

import '../constants/constants.dart';
import '../services/remote_config_service.dart';
import '../theme/extensions.dart';
import '../util/app_version.dart';
import '../util/dependencies.dart';

// TODO: Remove minimum version gate, RemoteConfig value and everything else related to it

/// Cover every route, including sign-in, while the installed release is unsupported
class MinimumVersionGate extends WatchingWidget {
  final Widget child;

  /// Keep the navigator available for supported versions
  const MinimumVersionGate({required this.child});

  /// Open the published Android listing or search for the localized iOS app name
  Future<void> openStore() async {
    final url = defaultTargetPlatform == TargetPlatform.android
        ? Uri.https('play.google.com', '/store/apps/details', {'id': 'com.josipkilic.bokun_spize'})
        : Uri.https('apps.apple.com', '/search', {'term': 'appName'.tr()});
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (error, stackTrace) {
      log('Could not open the app store', error: error, stackTrace: stackTrace);
    }
  }

  /// Restore access automatically when the minimum version is lowered
  @override
  Widget build(BuildContext context) {
    final minimum = watchPropertyValue<RemoteConfigService, String?>((service) => service.value.minimumSupportedVersion);
    if (minimum == null || !requiresAppUpdate(getIt.get<RemoteConfigService>().installedVersion, minimum)) {
      return child;
    }

    return Scaffold(
      backgroundColor: context.colors.scaffoldBackground,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(marginHorizontal),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'updateRequiredTitle'.tr(
                    args: ['appName'.tr()],
                  ),
                  textAlign: TextAlign.center,
                  style: context.textStyles.screenTitle,
                ),
                const SizedBox(height: 12),
                Text(
                  'updateRequiredBody'.tr(
                    args: [
                      minimum,
                      'appName'.tr(),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: openStore,
                  child: Text((defaultTargetPlatform == TargetPlatform.android ? 'openGooglePlay' : 'openAppStore').tr()),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
