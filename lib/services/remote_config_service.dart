import 'dart:async';
import 'dart:developer';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';

import '../util/app_version.dart';
import '../util/typedefs.dart';

class RemoteConfigService extends ValueNotifier<RemoteConfigState> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  /// Use the same defaults before initialization and for missing or invalid values
  static const RemoteConfigState defaults = (
    aiMealFreeWeeklyLimit: 5,
    maxFreeCalendarDays: 7,
    showImageMealListTile: false,
    mealImageWebpQuality: 50,
    minimumSearchLength: 3,
    searchDelay: Duration(milliseconds: 350),
    latestEntriesLimit: 100,
    stepsRefreshInterval: Duration(seconds: 2),
    speechListenFor: Duration(minutes: 5),
    speechPauseFor: Duration(seconds: 30),
    speechPhrasePause: Duration(milliseconds: 1500),
    firebaseTimeout: Duration(seconds: 5),
    aiMealsEnabled: true,
    aiDailySummaryEnabled: true,
    minimumSupportedVersion: null,
  );

  final FirebaseRemoteConfig config;

  RemoteConfigService({
    required this.config,
  }) : super(
         defaults,
       );

  ///
  /// INIT
  ///

  /// Restore the local cache before the first frame and refresh in the background
  Future<void> init() async {
    final version = getAppVersion();

    try {
      await config.ensureInitialized();
      publishSettings();
    } catch (error, stackTrace) {
      log(
        'Could not restore Remote Config',
        error: error,
        stackTrace: stackTrace,
      );
    }

    installedVersion = await version;

    if (!isDisposed) {
      unawaited(
        startUpdates(),
      );
    }
  }

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    isDisposed = true;
    updates?.cancel();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  String? installedVersion;
  var isDisposed = false;
  StreamSubscription<RemoteConfigUpdate>? updates;

  ///
  /// METHODS
  ///

  /// Fall back independently for each missing or invalid parameter
  static RemoteConfigState parseSettings(Map<String, String> settings) {
    /// Reject values outside the usable range for the consumer
    int integer(
      String key,
      int fallback, {
      required int max,
      int min = 1,
    }) {
      final number = int.tryParse(
        settings[key]?.trim() ?? '',
        radix: 10,
      );

      return number != null && number >= min && number <= max ? number : fallback;
    }

    /// Keep a malformed flag from disabling a feature
    bool flag(String key, bool fallback) =>
        bool.tryParse(
          settings[key]?.trim() ?? '',
          caseSensitive: false,
        ) ??
        fallback;

    final version = settings['minimum_supported_version']?.trim();

    return (
      aiMealFreeWeeklyLimit: integer(
        'ai_meal_free_weekly_limit',
        defaults.aiMealFreeWeeklyLimit,
        max: 10000,
      ),
      maxFreeCalendarDays: integer(
        'max_free_calendar_days',
        defaults.maxFreeCalendarDays,
        max: 3650,
      ),
      showImageMealListTile: flag(
        'show_image_meal_list_tile',
        defaults.showImageMealListTile,
      ),
      mealImageWebpQuality: integer(
        'meal_image_webp_quality',
        defaults.mealImageWebpQuality,
        min: 0,
        max: 100,
      ),
      minimumSearchLength: integer(
        'minimum_search_length',
        defaults.minimumSearchLength,
        max: 100,
      ),
      searchDelay: Duration(
        milliseconds: integer(
          'search_delay_ms',
          defaults.searchDelay.inMilliseconds,
          min: 0,
          max: 5000,
        ),
      ),
      latestEntriesLimit: integer(
        'latest_entries_limit',
        defaults.latestEntriesLimit,
        max: 1000,
      ),
      stepsRefreshInterval: Duration(
        seconds: integer(
          'steps_refresh_interval_seconds',
          defaults.stepsRefreshInterval.inSeconds,
          max: 3600,
        ),
      ),
      speechListenFor: Duration(
        seconds: integer(
          'speech_listen_seconds',
          defaults.speechListenFor.inSeconds,
          max: 3600,
        ),
      ),
      speechPauseFor: Duration(
        seconds: integer(
          'speech_pause_seconds',
          defaults.speechPauseFor.inSeconds,
          max: 3600,
        ),
      ),
      speechPhrasePause: Duration(
        milliseconds: integer(
          'speech_phrase_pause_ms',
          defaults.speechPhrasePause.inMilliseconds,
          max: 60000,
        ),
      ),
      firebaseTimeout: Duration(
        seconds: integer(
          'firebase_timeout_seconds',
          defaults.firebaseTimeout.inSeconds,
          max: 300,
        ),
      ),
      aiMealsEnabled: flag(
        'ai_meals_enabled',
        defaults.aiMealsEnabled,
      ),
      aiDailySummaryEnabled: flag(
        'ai_daily_summary_enabled',
        defaults.aiDailySummaryEnabled,
      ),
      minimumSupportedVersion: version != null && RegExp(r'^\d+\.\d+\.\d+$').hasMatch(version) ? version : defaults.minimumSupportedVersion,
    );
  }

  /// Limit routine network fetches while listening for newly published changes
  Future<void> startUpdates() async {
    try {
      await config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: value.firebaseTimeout,
          minimumFetchInterval: kDebugMode
              ? const Duration(
                  minutes: 1,
                )
              : const Duration(
                  hours: 12,
                ),
        ),
      );

      if (isDisposed) {
        return;
      }

      updates ??= config.onConfigUpdated.listen(
        (event) => unawaited(
          refresh(
            fetch: false,
          ),
        ),
        onError: (Object error, StackTrace stackTrace) => log(
          'Remote Config listener failed',
          error: error,
          stackTrace: stackTrace,
        ),
      );
    } catch (error, stackTrace) {
      log(
        'Could not configure Remote Config updates',
        error: error,
        stackTrace: stackTrace,
      );
    }

    if (!isDisposed) {
      await refresh(
        fetch: true,
      );
    }
  }

  /// Real-time events already include a fetch, so only startup needs to request one
  Future<void> refresh({required bool fetch}) async {
    try {
      if (fetch) {
        await config.fetchAndActivate();
      } else {
        await config.activate();
      }

      publishSettings();
    } catch (error, stackTrace) {
      log(
        'Could not refresh Remote Config',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Record equality avoids notifying listeners when the effective settings are unchanged
  void publishSettings() {
    if (!isDisposed) {
      value = parseSettings(
        config.getAll().map(
          (key, entry) => MapEntry(
            key,
            entry.asString(),
          ),
        ),
      );
    }
  }
}
