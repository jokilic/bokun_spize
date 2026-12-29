import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/weight_track/weight_track.dart';
import 'crashlytics.dart';

/// Parses single `weightTrack` document
WeightTrack? parseWeightTrackDocument(QueryDocumentSnapshot<Map<String, dynamic>> document) {
  try {
    return WeightTrack.fromMap(
      document.data(),
      id: document.id,
    );
  } catch (error, stackTrace) {
    reportHandledError(
      error: error,
      stackTrace: stackTrace,
      reason: 'weight_track_parse',
    );

    log(
      'Parsing weight track ${document.id} failed',
      error: error,
    );
    return null;
  }
}
