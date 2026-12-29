import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import 'crashlytics.dart';
import 'haptics.dart';
import 'snackbars.dart';

/// Open the localized section of the bilingual document over the current screen
Future<void> openDocument(
  BuildContext context, {
  required String file,
  required String croatianAnchor,
}) async {
  withLightImpact();
  final uri =
      Uri.https(
        'github.com',
        '/jokilic/bokun_spize/blob/main/$file',
      ).replace(
        fragment: context.locale.languageCode == 'hr' ? croatianAnchor : null,
      );

  try {
    if (await launchUrl(
      uri,
      mode: LaunchMode.inAppBrowserView,
    )) {
      return;
    }
    reportHandledError(
      error: StateError('Document unavailable'),
      stackTrace: StackTrace.current,
      reason: 'open_document',
    );
  } catch (error, stackTrace) {
    reportHandledError(
      error: error,
      stackTrace: stackTrace,
      reason: 'document',
    );

    debugPrint('Could not open $uri: $error');
  }

  if (context.mounted) {
    showSnackbar(
      context,
      icon: PhosphorIconsBold.info,
      text: 'documentOpenError'.tr(),
    );
  }
}
