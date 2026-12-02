import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/meal/food.dart';
import '../models/meal/meal.dart';

/// Reads a plain string or selects the requested language from a localized pair
String? getLocalizedString(
  Object? value, {
  required String languageCode,
}) {
  final localizedValue = value is Map ? value[languageCode] : value;
  return localizedValue is String ? localizedValue : null;
}

/// Parses a food in the active language and keeps its original fields for editing
Food? parseLocalizedFood(
  Object? value, {
  required String languageCode,
}) {
  if (value is! Map) {
    return null;
  }

  final food = Map<String, dynamic>.from(value);
  return Food.tryFromMap(
    {
      ...food,
      'name': getLocalizedString(food['name'], languageCode: languageCode),
      'unit': getLocalizedString(food['unit'], languageCode: languageCode),
    },
    localizedData: food,
  );
}

/// Returns the original compact AI fields for copies and edits
Map<String, dynamic>? getCompactLocalizedMealData(Map<String, dynamic> data) {
  final name = data['name'];

  if (name is! Map || name['en'] is! String || name['hr'] is! String) {
    return null;
  }

  return {
    'name': Map<String, dynamic>.from(name),
    'emoji': data['emoji'],
    'color': data['color'],
    'nutrition': data['nutrition'],
    'foods': data['foods'],
    'mealSummary': Map<String, dynamic>.from(data['mealSummary'] as Map),
  };
}

/// Parses one Firestore meal document into the active app language
Meal? parseMealDocument(
  QueryDocumentSnapshot<Map<String, dynamic>> document, {
  required String languageCode,
}) {
  try {
    final data = document.data();
    final localizedName = getLocalizedString(
      data['name'],
      languageCode: languageCode,
    );
    final hasLocalizedName = data['name'] is Map && localizedName != null;

    return Meal.fromMap(
      hasLocalizedName ? {...data, 'name': localizedName} : data,
      id: document.id,
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      originalText: data['originalText'] as String?,
      isLoading: data['isLoading'] as bool,
      errors: (data['errors'] as List?)?.whereType<String>().toList(),
      imageStoragePath: data['imageStoragePath'] as String?,
      imageBlurHash: data['imageBlurHash'] as String?,
      localizedData: getCompactLocalizedMealData(data),
      parseFood: hasLocalizedName ? (food) => parseLocalizedFood(food, languageCode: languageCode) : Food.tryFromMap,
    );
  } catch (error) {
    log(
      'Parsing meal ${document.id} failed',
      error: error,
    );
    return null;
  }
}
