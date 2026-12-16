import 'dart:core';

import '../models/weight_track/weight_track.dart';
import 'calendar_range.dart';

/// Deduplicates and sorts weight tracks using the Firestore query order
List<WeightTrack> mergeWeightTracks(Iterable<WeightTrack> weightTracks) {
  final weightTracksById = {
    for (final weightTrack in weightTracks) weightTrack.id: weightTrack,
  };

  return weightTracksById.values.toList()..sort(
    (a, b) {
      final dateComparison = b.dateTime.compareTo(a.dateTime);
      return dateComparison != 0 ? dateComparison : b.id.compareTo(a.id);
    },
  );
}

/// Includes the latest date and the preceding calendarDays - 1 dates
List<WeightTrack> getWeightTracksForGraph({
  required List<WeightTrack> weightTracks,
  required int calendarDays,
}) {
  final sortedWeightTracks = [...weightTracks]
    ..sort(
      (a, b) => b.dateTime.compareTo(
        a.dateTime,
      ),
    );

  final visibleCount = countEntriesInRange(
    entries: sortedWeightTracks,
    dateOf: (entry) => entry.dateTime,
    calendarDays: calendarDays,
  );

  return sortedWeightTracks.take(visibleCount).toList().reversed.toList();
}

/// Compare the current weight with the previous weight
double? getPreviousWeightChange({
  required List<WeightTrack> weightTracks,
  required WeightTrack weightTrack,
  required int index,
}) {
  final previousWeightTrack = index + 1 < weightTracks.length ? weightTracks[index + 1] : null;
  final weightChange = previousWeightTrack != null ? weightTrack.weight - previousWeightTrack.weight : null;

  return weightChange;
}
