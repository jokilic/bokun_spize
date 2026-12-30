import 'dart:async';
import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:health/health.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pedometer/pedometer.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/steps_with_date/steps_with_date.dart';
import '../../services/remote_config_service.dart';
import '../../util/crashlytics.dart';
import '../../util/null_state.dart';
import '../../util/steps_history.dart';
import '../../util/steps_with_date.dart';
import '../../util/tracking.dart';

class WalksController
    extends
        ValueNotifier<
          ({
            List<StepsWithDate>? stepsWithDate,
            bool? permissionAuthorized,
            bool isWalking,
            bool isLoading,
            bool isHistoryLoading,
            String? error,
          })
        >
    implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final Health health;
  final RemoteConfigService remoteConfig;
  final int calendarDays;

  WalksController({
    required this.health,
    required this.remoteConfig,
    required this.calendarDays,
  }) : super((
         stepsWithDate: null,
         permissionAuthorized: null,
         isWalking: false,
         isLoading: false,
         isHistoryLoading: false,
         error: null,
       ));

  ///
  /// INIT
  ///

  void init() {
    resumeStepsRefresh();
    refreshSteps();
  }

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    isDisposed = true;
    pauseStepsRefresh();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  final calendarDayOptions = [3, 7, 14, 30, 60, 90, allWalksCalendarDays];

  final stepsHistory = const StepsHistory();

  Timer? stepsRefreshTimer;
  Duration? refreshInterval;
  Stream<PedestrianStatus>? pedestrianStatusStream;
  StreamSubscription<PedestrianStatus>? pedestrianStatusSubscription;

  var isDisposed = false;
  var isStepsRefreshActive = false;
  var isRefreshingCurrentDaySteps = false;
  Object? lastStepRefreshErrorCode;
  DateTime? lastStepRefreshErrorLoggedAt;
  var isFetchingRemainingStepHistory = false;
  var hasRequestedHistoryPermission = false;

  ///
  /// METHODS
  ///

  /// Listens for walking changes
  void startWalkingDetection() {
    if (isDisposed || !isStepsRefreshActive || pedestrianStatusSubscription != null) {
      return;
    }

    if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }

    runZonedGuarded(
      () async {
        /// Initial permission requests are handled by `requestStepPermission()`
        if (defaultTargetPlatform == TargetPlatform.android && !(await Permission.activityRecognition.status).isGranted) {
          return;
        }

        /// The screen may have paused or another call may have subscribed while checking permission
        if (isDisposed || !isStepsRefreshActive || pedestrianStatusSubscription != null) {
          return;
        }

        /// Reuse the stream because pedometer 4.2.0 creates an internal Android listener on each getter call
        pedestrianStatusStream ??= Pedometer.pedestrianStatusStream;
        pedestrianStatusSubscription = pedestrianStatusStream!.listen(
          onPedestrianStatusChanged,
          onError: onPedestrianStatusError,
        );
      },
      onPedestrianStatusError,
    );
  }

  /// Updates walking state
  void onPedestrianStatusChanged(PedestrianStatus status) {
    if (!isStepsRefreshActive) {
      return;
    }

    updateState(
      isWalking: status.status == 'walking',
    );
  }

  /// Resets walking state when data is unavailable
  void onPedestrianStatusError(Object error, StackTrace stackTrace) {
    if (isDisposed) {
      return;
    }

    updateState(
      isWalking: false,
    );

    log(
      'Walking detection failed',
      error: error,
    );

    if (error is Error || error is PlatformException) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'walking_detection_failed',
        filter: stepErrorFilter,
      );
    }
  }

  /// Starts step refreshes and walking detection while [WalksScreen] is active
  void resumeStepsRefresh() {
    if (isDisposed || isStepsRefreshActive) {
      return;
    }

    isStepsRefreshActive = true;
    startWalkingDetection();

    /// Refresh immediately when returning to an already loaded [WalksScreen]
    if (value.stepsWithDate != null && value.permissionAuthorized == true && !value.isLoading) {
      refreshCurrentDaySteps();
    }

    remoteConfig.addListener(scheduleStepsRefresh);
    scheduleStepsRefresh();
  }

  /// Replace only the timer when the polling interval changes
  void scheduleStepsRefresh() {
    final interval = remoteConfig.value.stepsRefreshInterval;
    if (!isStepsRefreshActive || refreshInterval == interval) {
      return;
    }

    refreshInterval = interval;
    stepsRefreshTimer?.cancel();
    stepsRefreshTimer = Timer.periodic(
      interval,
      (_) {
        if (value.isWalking && value.permissionAuthorized == true && !value.isLoading) {
          refreshCurrentDaySteps();
        }
      },
    );
  }

  /// Stops step refreshes and the walking subscription while [WalksScreen] is inactive
  void pauseStepsRefresh() {
    isStepsRefreshActive = false;
    remoteConfig.removeListener(scheduleStepsRefresh);
    refreshInterval = null;
    lastStepRefreshErrorCode = null;
    lastStepRefreshErrorLoggedAt = null;
    stepsRefreshTimer?.cancel();
    stepsRefreshTimer = null;

    pedestrianStatusSubscription?.cancel();
    pedestrianStatusSubscription = null;

    updateState(
      isWalking: false,
    );
  }

  /// Fetches and updates only the current day steps
  Future<void> refreshCurrentDaySteps() async {
    if (isDisposed || !isStepsRefreshActive || isRefreshingCurrentDaySteps || value.isLoading) {
      return;
    }

    isRefreshingCurrentDaySteps = true;

    try {
      final now = DateTime.now();
      final startOfDay = DateUtils.dateOnly(now);

      /// Fetch today's total and replace only today's entry
      final steps = await health.getTotalStepsInInterval(
        startOfDay,
        now,
      );

      /// Ignore a result completed after leaving [WalksScreen]
      if (isDisposed || !isStepsRefreshActive || value.isLoading) {
        return;
      }

      final stepsWithDate = [...?value.stepsWithDate]
        ..removeWhere(
          (stepWithDate) => DateUtils.isSameDay(
            stepWithDate.dateTime,
            startOfDay,
          ),
        )
        ..add(
          StepsWithDate(
            dateTime: startOfDay,
            steps: steps,
          ),
        );

      lastStepRefreshErrorCode = null;
      lastStepRefreshErrorLoggedAt = null;
      updateState(
        stepsWithDate: stepsWithDate,
      );
    } on HealthException catch (error, stackTrace) {
      logStepRefreshFailure(error.errorCode, error, stackTrace);

      /// A denied read cannot recover through the periodic refresh
      if (error.errorCode == HealthErrorCode.permissionDenied) {
        updateState(
          permissionAuthorized: false,
          error: getHealthErrorMessage(error),
        );
      }
    } catch (error, stackTrace) {
      logStepRefreshFailure(error.runtimeType, error, stackTrace);
    } finally {
      isRefreshingCurrentDaySteps = false;
    }
  }

  /// Logs new refresh failures immediately and repeated failures at most once per minute
  void logStepRefreshFailure(Object code, Object error, StackTrace stackTrace) {
    if (!isStepsRefreshActive) {
      return;
    }

    final now = DateTime.now();
    final lastLoggedAt = lastStepRefreshErrorLoggedAt;
    if (code == lastStepRefreshErrorCode && lastLoggedAt != null && now.difference(lastLoggedAt) < const Duration(minutes: 1)) {
      return;
    }

    if (code != lastStepRefreshErrorCode) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'step_refresh',
        filter: stepErrorFilter,
      );
    }
    lastStepRefreshErrorCode = code;
    lastStepRefreshErrorLoggedAt = now;
    log(
      'Refreshing today steps failed',
      error: code,
    );
  }

  /// Exclude normal permission and device lock states from health diagnostics
  Iterable<String>? stepErrorFilter(Object error) {
    if (error is HealthException) {
      if (error.errorCode == HealthErrorCode.permissionDenied) {
        /// Read failures are not additional authorization prompt results
        if (value.permissionAuthorized == true) {
          track(
            AnalyticsEvent.stepAccessDenied,
          );
        }
        return null;
      }
      if (error.errorCode == HealthErrorCode.deviceLocked) {
        return null;
      }
    }
    return [
      if (error is HealthException) error.errorCode.name,
    ];
  }

  /// HealthKit can confirm prompt completion without revealing read access
  void recordStepPermission(String type, String outcome) => track(
    AnalyticsEvent.stepPermissionResult,
    parameters: {
      'type': type,
      'outcome': outcome,
    },
  );

  /// Pair each authorization call with one result even if the SDK throws
  Future<bool> requestTrackedPermission(String type, Future<bool> Function() request) async {
    track(
      AnalyticsEvent.stepPermissionRequested,
      parameters: {
        'type': type,
      },
    );
    try {
      final granted = await request();
      final healthKit = type == 'steps' && defaultTargetPlatform == TargetPlatform.iOS;
      recordStepPermission(type, healthKit ? (granted ? 'completed' : 'incomplete') : (granted ? 'granted' : 'denied'));
      return granted;
    } catch (error) {
      final denied = error is HealthException && error.errorCode == HealthErrorCode.permissionDenied;
      recordStepPermission(type, denied ? 'denied' : 'error');
      rethrow;
    }
  }

  /// Requests read access to step data from `Apple Health` or `Health Connect`
  Future<({bool granted, String? error})> requestStepPermission() async {
    /// Declare `types` and `permissions`
    const types = [HealthDataType.STEPS];
    const permissions = [HealthDataAccess.READ];

    /// Handle `Android` permissions
    if (defaultTargetPlatform == TargetPlatform.android) {
      final activityGranted = await requestTrackedPermission(
        'activity',
        () async => (await Permission.activityRecognition.request()).isGranted,
      );
      if (!activityGranted) {
        updateState(
          isWalking: false,
        );

        return (
          granted: false,
          error: 'walksErrorActivityPermissionNotGranted'.tr(),
        );
      }

      /// Start walking detection after permission succeeds, including after a retry
      startWalkingDetection();

      /// Check if `Health Connect` is available
      final healthConnectAvailable = await health.isHealthConnectAvailable();

      if (!healthConnectAvailable) {
        track(
          AnalyticsEvent.healthConnectUnavailable,
        );
        return (
          granted: false,
          error: 'walksErrorHealthConnectNotAvailable'.tr(),
        );
      }
    }

    /// Check the actual read permission state where the platform exposes it
    final hasPermission = await health.hasPermissions(
      types,
      permissions: permissions,
    );

    if (hasPermission == true) {
      return (granted: true, error: null);
    }

    /// `HealthKit` only reports whether another authorization sheet is needed
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final authorizationStatus = await health.getRequestStatusForAuthorization(
          types,
          permissions: permissions,
        );

        if (authorizationStatus == HealthAuthorizationRequestStatus.unnecessary) {
          return (granted: true, error: null);
        }
      } on PlatformException catch (error, stackTrace) {
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'step_authorization_status',
          filter: stepErrorFilter,
        );

        /// Fall back to the normal authorization request when HealthKit cannot determine the status
        log(
          'Step authorization status is unavailable',
          error: error,
        );
      }
    }

    /// Request authorization when access is missing or HealthKit can show its sheet
    final granted = await requestTrackedPermission(
      'steps',
      () => health.requestAuthorization(types, permissions: permissions),
    );
    return (
      granted: granted,
      error: granted ? null : 'walksErrorStepAccessNotGranted'.tr(),
    );
  }

  /// Requests access to older Android records while retaining ordinary step access
  Future<void> requestStepHistoryPermission() async {
    if (defaultTargetPlatform != TargetPlatform.android || hasRequestedHistoryPermission) {
      return;
    }

    hasRequestedHistoryPermission = true;

    try {
      if (await health.isHealthDataHistoryAvailable() && !await health.isHealthDataHistoryAuthorized()) {
        await requestTrackedPermission('history', health.requestHealthDataHistoryAuthorization);
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'step_history_permission',
        filter: stepErrorFilter,
      );

      log(
        'Step history permission is unavailable',
        error: error,
      );
    }
  }

  /// Requests permission and fetches the latest five calendar days before loading graph data
  Future<void> refreshSteps() async {
    if (isDisposed || value.isLoading || value.isHistoryLoading || isFetchingRemainingStepHistory) {
      return;
    }

    /// Clear previous data and enable both the list and graph loaders
    updateState(
      stepsWithDate: const [],
      permissionAuthorized: null,
      isLoading: true,
      isHistoryLoading: true,
      error: null,
    );

    try {
      /// Configure Health and request step access before fetching data
      await health.configure();

      /// Request and handle permissions
      final permissionResult = await requestStepPermission();

      /// Permissions not granted, return error
      if (!permissionResult.granted) {
        updateState(
          permissionAuthorized: false,
          isHistoryLoading: false,
          error: permissionResult.error ?? 'walksErrorStepAccessUnavailable'.tr(),
        );
        return;
      }

      /// Request access to older Android history when available
      await requestStepHistoryPermission();

      if (isDisposed) {
        return;
      }

      /// Permission is confirmed before step data starts loading
      updateState(
        permissionAuthorized: true,
      );

      final now = DateTime.now();
      final today = DateUtils.dateOnly(now);

      final recentHistoryStart = DateTime(
        today.year,
        today.month,
        today.day - 4,
      );

      final stepsByDate = <DateTime, StepsWithDate>{
        today: StepsWithDate(
          dateTime: today,
          steps: 0,
        ),
      };

      /// Fetch the latest five calendar days, including today
      final recentSteps = await stepsHistory.getDailySteps(
        recentHistoryStart,
        now,
      );

      if (isDisposed) {
        return;
      }

      for (final entry in recentSteps) {
        final date = DateUtils.dateOnly(
          entry.dateTime,
        );

        /// Keep only past days with recorded steps, but always include today
        if (entry.steps > 0 || date == today) {
          stepsByDate[date] = StepsWithDate(
            dateTime: date,
            steps: entry.steps,
          );
        }
      }

      /// Show the first results while keeping isHistoryLoading enabled
      updateState(
        stepsWithDate: stepsByDate.values.toList()
          ..sort(
            (a, b) => a.dateTime.compareTo(
              b.dateTime,
            ),
          ),
        permissionAuthorized: true,
        isLoading: false,
        error: null,
      );

      /// Start the graph history fetch without awaiting it
      unawaited(
        fetchGraphStepHistory(
          today: today,
          historyEnd: recentHistoryStart,
        ),
      );
    } on HealthException catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'fetch_steps',
        filter: stepErrorFilter,
      );

      log(
        'Fetching steps failed',
        error: error,
      );

      updateState(
        permissionAuthorized: error.errorCode == HealthErrorCode.permissionDenied ? false : value.permissionAuthorized,
        error: getHealthErrorMessage(error),
        isHistoryLoading: false,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'fetch_steps',
        filter: stepErrorFilter,
      );

      log(
        'Fetching steps failed',
        error: error,
      );

      updateState(
        error: 'walksErrorHealthDataUnavailable'.tr(),
        isHistoryLoading: false,
      );
    } finally {
      updateState(
        isLoading: false,
      );
    }
  }

  /// Completes the selected graph and comparison ranges before fetching older history
  Future<void> fetchGraphStepHistory({
    required DateTime today,
    required DateTime historyEnd,
  }) async {
    if (isDisposed) {
      return;
    }

    try {
      final stepsByDate = <DateTime, StepsWithDate>{
        for (final entry in value.stepsWithDate ?? const <StepsWithDate>[]) entry.dateTime: entry,
      };
      DateTime? latestCompletedDate;

      /// Anchor the graph to the latest recorded day before today
      for (final entry in stepsByDate.values) {
        if (entry.steps > 0 && entry.dateTime.isBefore(today) && (latestCompletedDate == null || entry.dateTime.isAfter(latestCompletedDate))) {
          latestCompletedDate = entry.dateTime;
        }
      }

      /// Find the latest completed day directly when the initial window is empty
      if (latestCompletedDate == null) {
        final latestDate = await stepsHistory.getLatestStepDate(historyEnd);

        if (isDisposed) {
          return;
        }

        latestCompletedDate = latestDate == null ? null : DateUtils.dateOnly(latestDate);
      }

      if (latestCompletedDate == null) {
        updateState(
          isHistoryLoading: false,
        );
        return;
      }

      /// For All, load the latest completed day first and let the existing backfill load older days
      final historyStart = DateTime(
        latestCompletedDate.year,
        latestCompletedDate.month,
        latestCompletedDate.day - calendarDays,
      );

      /// Fetch only the interval not covered by the initial window
      if (historyStart.isBefore(historyEnd)) {
        final graphSteps = await stepsHistory.getDailySteps(
          historyStart,
          historyEnd,
        );

        if (isDisposed) {
          return;
        }

        for (final entry in graphSteps) {
          final date = DateUtils.dateOnly(entry.dateTime);

          if (entry.steps > 0 && date.isBefore(today)) {
            stepsByDate[date] = StepsWithDate(
              dateTime: date,
              steps: entry.steps,
            );
          }
        }
      }

      /// Preserve any current-day refresh completed while fetching graph data
      stepsByDate.addAll({
        for (final entry in value.stepsWithDate ?? const <StepsWithDate>[]) entry.dateTime: entry,
      });

      /// Keep the graph space reserved if older history could supply the second completed day
      updateState(
        stepsWithDate: stepsByDate.values.toList()
          ..sort(
            (a, b) => a.dateTime.compareTo(
              b.dateTime,
            ),
          ),
        isHistoryLoading: stepsByDate.keys.where((date) => date.isBefore(today)).length < 2,
      );

      /// Start the backfill at the oldest boundary already covered
      unawaited(
        fetchRemainingStepHistory(
          today: today,
          historyEnd: historyStart.isBefore(historyEnd) ? historyStart : historyEnd,
        ),
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'graph_step_history',
        filter: stepErrorFilter,
      );

      log(
        'Fetching graph step history failed',
        error: error,
      );

      updateState(
        isHistoryLoading: false,
      );
    }
  }

  /// Publishes all accessible older history in batches for the logs and All graph range
  Future<void> fetchRemainingStepHistory({
    required DateTime today,
    required DateTime historyEnd,
  }) async {
    if (isDisposed || isFetchingRemainingStepHistory) {
      return;
    }

    isFetchingRemainingStepHistory = true;

    try {
      /// Use getEarliestStepDate to find the remaining history boundary
      final earliestDate = await stepsHistory.getEarliestStepDate(
        historyEnd,
      );

      if (isDisposed || earliestDate == null) {
        return;
      }

      final historyStart = DateUtils.dateOnly(
        earliestDate,
      );
      final historicalStepsByDate = <DateTime, StepsWithDate>{};
      var batchEnd = historyEnd;

      /// Fetch the remaining daily totals in yearly batches
      while (batchEnd.isAfter(historyStart)) {
        if (isDisposed) {
          return;
        }

        final proposedStart = DateTime(
          batchEnd.year,
          batchEnd.month,
          batchEnd.day - 365,
        );
        final batchStart = proposedStart.isBefore(historyStart) ? historyStart : proposedStart;
        final batch = await stepsHistory.getDailySteps(
          batchStart,
          batchEnd,
        );

        if (isDisposed) {
          return;
        }

        for (final entry in batch) {
          if (entry.steps > 0) {
            final date = DateUtils.dateOnly(
              entry.dateTime,
            );

            historicalStepsByDate[date] = StepsWithDate(
              dateTime: date,
              steps: entry.steps,
            );
          }
        }

        /// Publish every completed batch while preserving newer and live step data
        final allStepsByDate = <DateTime, StepsWithDate>{
          ...historicalStepsByDate,
          for (final entry in value.stepsWithDate ?? const <StepsWithDate>[]) entry.dateTime: entry,
        };

        updateState(
          isHistoryLoading: value.isHistoryLoading && allStepsByDate.keys.where((date) => date.isBefore(today)).length < 2,
          stepsWithDate: allStepsByDate.values.toList()
            ..sort(
              (a, b) => a.dateTime.compareTo(
                b.dateTime,
              ),
            ),
        );

        batchEnd = batchStart;
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'remaining_step_history',
        filter: stepErrorFilter,
      );

      log(
        'Fetching remaining step history failed',
        error: error,
      );
    } finally {
      isFetchingRemainingStepHistory = false;

      /// Collapse the placeholder when history ends without enough records
      if (value.isHistoryLoading) {
        updateState(
          isHistoryLoading: false,
        );
      }
    }
  }

  /// Maps structured health failures to safe messages for the walks screen
  String getHealthErrorMessage(HealthException error) {
    if (error.errorCode == HealthErrorCode.deviceLocked) {
      return 'walksErrorDeviceLocked'.tr();
    }

    if (error.isRetryable) {
      return 'walksErrorHealthDataTemporarilyUnavailable'.tr();
    }

    return switch (error.errorCode) {
      HealthErrorCode.permissionDenied => 'walksErrorStepAccessNotGranted'.tr(),
      HealthErrorCode.notSupported => 'walksErrorStepAccessUnavailable'.tr(),
      HealthErrorCode.invalidArgument || HealthErrorCode.dataTooLarge || HealthErrorCode.unknown => 'walksErrorHealthDataUnavailable'.tr(),
      _ => 'walksErrorHealthDataUnavailable'.tr(),
    };
  }

  /// Updates `state`
  void updateState({
    List<StepsWithDate>? stepsWithDate,
    Object? permissionAuthorized = nullStateNoChange,
    bool? isLoading,
    bool? isHistoryLoading,
    bool? isWalking,
    Object? error = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      stepsWithDate: stepsWithDate ?? value.stepsWithDate,
      permissionAuthorized: identical(permissionAuthorized, nullStateNoChange) ? value.permissionAuthorized : permissionAuthorized as bool?,
      isLoading: isLoading ?? value.isLoading,
      isHistoryLoading: isHistoryLoading ?? value.isHistoryLoading,
      isWalking: isWalking ?? value.isWalking,
      error: identical(error, nullStateNoChange) ? value.error : error as String?,
    );
  }
}
