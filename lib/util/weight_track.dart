import 'dart:core';

import '../models/weight_track/weight_track.dart';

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

  final latestDateTime = sortedWeightTracks.isEmpty ? null : sortedWeightTracks.first.dateTime;
  final latestDate = latestDateTime == null
      ? null
      : DateTime.utc(
          latestDateTime.year,
          latestDateTime.month,
          latestDateTime.day,
        );

  final visibleWeightTracks = sortedWeightTracks
      .where((weightTrack) {
        if (latestDate == null) {
          return false;
        }

        final dateTime = weightTrack.dateTime;
        final date = DateTime.utc(
          dateTime.year,
          dateTime.month,
          dateTime.day,
        );
        final differenceInDays = latestDate.difference(date).inDays;

        return differenceInDays >= 0 && differenceInDays < calendarDays;
      })
      .toList()
      .reversed
      .toList();

  return visibleWeightTracks;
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
