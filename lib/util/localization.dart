// ignore_for_file: implementation_imports

import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:easy_localization/src/easy_localization_controller.dart';
import 'package:easy_localization/src/localization.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../generated/codegen_loader.g.dart';
import 'crashlytics.dart';

/// Initialize [EasyLocalization] & return active `locale`
Future<Locale?> initializeLocalization() async {
  try {
    await EasyLocalization.ensureInitialized();

    final controller = EasyLocalizationController(
      useOnlyLangCode: true,
      supportedLocales: const [
        Locale('hr'),
        Locale('en'),
      ],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      saveLocale: true,
      useFallbackTranslations: true,
      assetLoader: const CodegenLoader(),
      onLoadError: (e) {},
    );

    await controller.loadTranslations();

    Localization.load(
      controller.locale,
      ignorePluralRules: false,
      translations: controller.translations,
      fallbackTranslations: controller.fallbackTranslations,
    );

    await initializeDateFormatting('en');
    await initializeDateFormatting('hr');

    return controller.locale;
  } catch (error, stackTrace) {
    reportHandledError(
      error: error,
      stackTrace: stackTrace,
      reason: 'initialize_localization',
    );
    log(
      'Localization initialization failed',
      error: error,
    );
    return null;
  }
}
