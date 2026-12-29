import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../models/weight_track/weight_track.dart';
import '../../services/firebase_service.dart';
import '../../util/crashlytics.dart';
import '../../util/null_state.dart';
import '../../util/snackbars.dart';
import '../../util/tracking.dart';
import '../../util/weight_track.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import 'widgets/weights_add_weight_sheet.dart';

class WeightsController extends ValueNotifier<({List<WeightTrack> weightTracks, bool isLoading, bool isHistoryLoading, String? error})> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;
  int calendarDays;

  WeightsController({
    required this.firebase,
    required this.calendarDays,
  }) : super((
         weightTracks: const [],
         isLoading: false,
         isHistoryLoading: false,
         error: null,
       ));

  ///
  /// INIT
  ///

  /// Loads the latest measurements when the controller is created
  void init() => fetchLatestWeightTracks();

  ///
  /// DISPOSE
  ///

  /// Prevents pending reads from updating a disposed controller
  @override
  void onDispose() {
    isDisposed = true;
    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  /// Oldest covered timestamp, with an ID when coverage stops partway through it
  ({DateTime dateTime, String? id})? historyBoundary;

  final calendarDayOptions = [3, 7, 14, 30, 60, 90];

  static const initialWeightTracksPageSize = 5;

  var isDisposed = false;
  var weightTracksRequestId = 0;

  ///
  /// GETTERS
  ///

  /// Returns the comparison day if the loaded history does not cover it yet
  DateTime? get missingHistoryStart {
    final latest = value.weightTracks.firstOrNull?.dateTime;
    final boundary = historyBoundary;
    if (latest == null || boundary == null) {
      return null;
    }

    final start = DateTime(latest.year, latest.month, latest.day - calendarDays);
    if (boundary.dateTime.isBefore(start) || (boundary.dateTime == start && boundary.id == null)) {
      return null;
    }

    return start;
  }

  /// Reuses loaded measurements and requests only uncovered dates
  void setCalendarDays(int days) {
    calendarDays = days;
    ensureWeightHistory();
  }

  /// Fetch older entries if the range extends beyond the loaded history
  void ensureWeightHistory() {
    if (isDisposed || value.isLoading || value.isHistoryLoading || missingHistoryStart == null) {
      return;
    }

    updateState(
      isHistoryLoading: true,
    );

    fetchWeightHistory();
  }

  ///
  /// METHODS
  ///

  /// Shows the first five measurements before loading any missing dates
  Future<void> fetchLatestWeightTracks() async {
    if (isDisposed || value.isLoading) {
      return;
    }

    final requestId = ++weightTracksRequestId;
    historyBoundary = null;
    updateState(
      weightTracks: const [],
      isLoading: true,
      isHistoryLoading: true,
      error: null,
    );

    final tracks = await firebase.getLatestWeightTracks(
      pageSize: initialWeightTracksPageSize,
    );

    if (isDisposed || requestId != weightTracksRequestId) {
      return;
    }

    if (tracks == null) {
      updateState(
        isLoading: false,
        isHistoryLoading: false,
        error: 'weightsErrorTracksCouldNotBeLoaded'.tr(),
      );
      return;
    }

    track(
      AnalyticsEvent.weightHistoryLoaded,
      parameters: {
        'page': 'initial',
      },
    );
    // A shorter result already covers the entire collection
    if (tracks.length == initialWeightTracksPageSize) {
      historyBoundary = (dateTime: tracks.last.dateTime, id: tracks.last.id);
    }

    updateState(
      weightTracks: tracks,
      isLoading: false,
    );
    await fetchWeightHistory();
  }

  /// Extends coverage through the comparison day and rechecks changes made during the read
  Future<void> fetchWeightHistory() async {
    final requestId = weightTracksRequestId;

    try {
      while (!isDisposed && requestId == weightTracksRequestId) {
        final start = missingHistoryStart;
        final boundary = historyBoundary;
        if (start == null || boundary == null) {
          break;
        }

        final tracks = await firebase.getWeightTracksInRange(
          start: start,
          before: boundary.dateTime,
          beforeId: boundary.id,
        );

        if (isDisposed || requestId != weightTracksRequestId || tracks == null || historyBoundary == null) {
          return;
        }

        track(
          AnalyticsEvent.weightHistoryLoaded,
          parameters: {
            'page': 'older',
          },
        );
        // Remember empty dates too so widening the range never rereads them
        historyBoundary = (dateTime: start, id: null);
        updateState(
          weightTracks: mergeWeightTracks([...tracks, ...value.weightTracks]),
        );
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'weight_history',
      );

      log(
        'Fetching weight history failed',
        error: error,
      );
    } finally {
      if (requestId == weightTracksRequestId) {
        updateState(
          isHistoryLoading: false,
        );
      }
    }
  }

  /// Restarts the initial page request after an error
  void retryWeightTracks() => fetchLatestWeightTracks();

  /// Adds [weightTrack] to Firebase
  Future<void> addWeightTrack({
    required String weightTrackId,
    required DateTime dateTime,
    required double weight,
    required BuildContext context,
  }) async {
    final newWeightTrack = WeightTrack(
      id: weightTrackId,
      dateTime: dateTime,
      weight: weight,
    );
    final success = await firebase.writeWeightTrack(
      newWeightTrack: newWeightTrack,
    );

    if (success) {
      track(
        AnalyticsEvent.weightAdded,
      );
      updateState(
        weightTracks: mergeWeightTracks([...value.weightTracks, newWeightTrack]),
      );
    }

    /// Add failed, show error snackbar
    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: 'weightAddFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Deletes [weightTrack] from Firebase
  Future<void> deleteWeightTrack({
    required WeightTrack weightTrack,
    required BuildContext context,
  }) async {
    final success = await firebase.deleteWeightTrack(
      weightTrack: weightTrack,
    );

    if (success) {
      track(
        AnalyticsEvent.weightDeleted,
      );
      final remaining = value.weightTracks.where((entry) => entry.id != weightTrack.id).toList();
      // Removing the last loaded entry can leave older measurements outside the known range
      if (remaining.isEmpty && historyBoundary != null) {
        await fetchLatestWeightTracks();
      } else {
        updateState(weightTracks: remaining);
        ensureWeightHistory();
      }
    }

    /// Delete failed, show error snackbar
    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: 'weightDeleteFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Opens [WeightsAddWeightSheet] and adds new `weight`
  Future<void> onAddWeightPressed({
    required BuildContext context,
    required double initialWeight,
    required String weightTrackId,
  }) async => showBlurredModalBottomSheet(
    sheet: SheetName.weightsAddWeight,
    context: context,
    builder: (sheetContext) => WeightsAddWeightSheet(
      key: ValueKey(weightTrackId),
      initialWeight: initialWeight,
      onSavePressed: ({required newWeight, required dateTime}) {
        HapticFeedback.lightImpact();
        addWeightTrack(
          weightTrackId: weightTrackId,
          dateTime: dateTime,
          weight: newWeight,
          context: context,
        );

        if (sheetContext.mounted) {
          Navigator.of(sheetContext).pop();
        }
      },
    ),
  );

  /// Updates `state`
  void updateState({
    List<WeightTrack>? weightTracks,
    bool? isLoading,
    bool? isHistoryLoading,
    Object? error = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      weightTracks: weightTracks ?? value.weightTracks,
      isLoading: isLoading ?? value.isLoading,
      isHistoryLoading: isHistoryLoading ?? value.isHistoryLoading,
      error: identical(error, nullStateNoChange) ? value.error : error as String?,
    );
  }
}
