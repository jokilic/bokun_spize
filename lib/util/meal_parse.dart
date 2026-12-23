import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/meal/meal.dart';

/// Parses an existing Firestore meal document into the requested language
Meal? parseMealDocument(
  DocumentSnapshot<Map<String, dynamic>> document, {
  String languageCode = 'en',
}) {
  try {
    final data = document.data();
    if (data == null) {
      return null;
    }

    return Meal.fromMap(data, id: document.id, languageCode: languageCode);
  } catch (error) {
    log(
      'Parsing meal ${document.id} failed',
      error: error,
    );
    return null;
  }
}
