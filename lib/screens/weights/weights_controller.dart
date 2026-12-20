import 'dart:async';
import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../models/weight_track/weight_track.dart';
import '../../services/firebase_service.dart';
import '../../util/null_state.dart';
import '../../util/snackbars.dart';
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

  void init() => listenToLatestWeightTracks();

  ///
  /// DISPOSE
  ///

  @override
  Future<void> onDispose() async {
    isDisposed = true;
    await weightTracksSubscription?.cancel();
    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  StreamSubscription<List<WeightTrack>?>? weightTracksSubscription;

  /// Oldest covered timestamp, with an ID when coverage stops partway through it
  ({DateTime dateTime, String? id})? historyBoundary;
  List<WeightTrack> latestWeightTracks = const [];
  List<WeightTrack> additionalWeightTracks = const [];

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

  /// Listens to the latest weight tracks and resets the loaded date range
  Future<void> listenToLatestWeightTracks() async {
    if (isDisposed || value.isLoading) {
      return;
    }

    /// Invalidate previous requests and reset the loaded date range
    final requestId = ++weightTracksRequestId;
    historyBoundary = null;
    latestWeightTracks = const [];
    additionalWeightTracks = const [];

    /// Enable both the list and graph loaders
    updateState(
      weightTracks: const [],
      isLoading: true,
      isHistoryLoading: true,
      error: null,
    );

    /// Cancel the previous listener before subscribing again
    await weightTracksSubscription?.cancel();

    if (isDisposed || requestId != weightTracksRequestId) {
      return;
    }

    /// Listen to the latest five weight entries
    weightTracksSubscription = firebase
        .listenToLatestWeightTracks(
          pageSize: initialWeightTracksPageSize,
        )
        .listen(
          onLatestWeightTracksChanged,
          onError: onLatestWeightTracksError,
        );
  }

  /// Merges changes from the latest weight track listener with previously loaded history
  void onLatestWeightTracksChanged(List<WeightTrack>? weightTracks) {
    if (isDisposed) {
      return;
    }

    if (weightTracks == null) {
      latestWeightTracks = const [];
      additionalWeightTracks = const [];
      historyBoundary = null;
      weightTracksRequestId++;

      updateState(
        weightTracks: const [],
        isLoading: false,
        isHistoryLoading: false,
        error: 'weightsErrorTracksCouldNotBeLoaded'.tr(),
      );
      return;
    }

    /// The listener already covers the entire collection
    if (weightTracks.length < initialWeightTracksPageSize) {
      historyBoundary = null;
      additionalWeightTracks = const [];
    } else {
      final oldest = weightTracks.last;
      final boundary = historyBoundary;
      if (boundary == null ||
          oldest.dateTime.isBefore(boundary.dateTime) ||
          (oldest.dateTime == boundary.dateTime && boundary.id != null && oldest.id.compareTo(boundary.id!) < 0)) {
        historyBoundary = (dateTime: oldest.dateTime, id: oldest.id);
      }

      /// Keep displaced measurements only if they fall outside the live results
      additionalWeightTracks =
          mergeWeightTracks(
                [...additionalWeightTracks, ...latestWeightTracks],
              )
              .where(
                (entry) => entry.dateTime.isBefore(oldest.dateTime) || (entry.dateTime == oldest.dateTime && entry.id.compareTo(oldest.id) < 0),
              )
              .toList();
    }

    final isFirstSnapshot = value.isLoading;
    latestWeightTracks = weightTracks;
    updateState(
      weightTracks: mergeWeightTracks([
        ...additionalWeightTracks,
        ...latestWeightTracks,
      ]),
      isLoading: false,
      error: null,
    );

    if (isFirstSnapshot) {
      fetchWeightHistory();
    } else {
      ensureWeightHistory();
    }
  }

  /// Handles unexpected latest weight track listener errors
  void onLatestWeightTracksError(Object error, StackTrace stackTrace) => onLatestWeightTracksChanged(null);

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

        // Remember empty dates too so widening the range never rereads them
        if (!historyBoundary!.dateTime.isBefore(start)) {
          historyBoundary = (
            dateTime: start,
            id: null,
          );
        }
        additionalWeightTracks = mergeWeightTracks([
          ...tracks,
          ...additionalWeightTracks,
        ]);
        updateState(
          weightTracks: mergeWeightTracks([
            ...additionalWeightTracks,
            ...latestWeightTracks,
          ]),
        );
      }
    } catch (error) {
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
  void retryWeightTracks() => listenToLatestWeightTracks();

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
      additionalWeightTracks = mergeWeightTracks(
        [...additionalWeightTracks, newWeightTrack],
      );

      updateState(
        weightTracks: mergeWeightTracks(
          [...additionalWeightTracks, ...latestWeightTracks],
        ),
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
      latestWeightTracks = latestWeightTracks
          .where(
            (entry) => entry.id != weightTrack.id,
          )
          .toList();
      additionalWeightTracks = additionalWeightTracks
          .where(
            (entry) => entry.id != weightTrack.id,
          )
          .toList();

      updateState(
        weightTracks: mergeWeightTracks(
          [...additionalWeightTracks, ...latestWeightTracks],
        ),
      );
      ensureWeightHistory();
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
