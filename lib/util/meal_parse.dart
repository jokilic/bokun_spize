import 'dart:developer';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/meal/food.dart';
import '../models/meal/meal.dart';
import 'typedefs.dart';

/// Reads a plain string or selects the requested language from a localized pair
String? getLocalizedString(
  Object? value, {
  required String languageCode,
}) {
  final localizedValue = value is Map ? value[languageCode] : value;
  return localizedValue is String ? localizedValue : null;
}

/// Checks whether a food has a bilingual name or unit
bool hasLocalizedFoodText(Object? food) => food is Map && (food['name'] is Map || food['unit'] is Map);

/// Reads a recognized error code and both translations
MealError? parseMealError(Object? value) {
  if (value case {
    'code': final String code,
    'en': final String en,
    'hr': final String hr,
  }) {
    if (MealErrorType.fromCode(code) case final type?) {
      return (
        type: type,
        en: en,
        hr: hr,
      );
    }
  }

  return null;
}

/// Parses a food in the active language and keeps its translations for editing
Food? parseLocalizedFood(
  Object? value, {
  required String languageCode,
}) {
  if (!hasLocalizedFoodText(value)) {
    return Food.tryFromMap(value);
  }

  final food = Map<String, dynamic>.from(value! as Map);
  return Food.tryFromMap(
    {
      ...food,
      'name': getLocalizedString(food['name'], languageCode: languageCode),
      'unit': getLocalizedString(food['unit'], languageCode: languageCode),
    },
    localizedData: food,
  );
}

/// Keeps the stored fields for copies and edits when a meal or food has translations
Map<String, dynamic>? getCompactLocalizedMealData(Map<String, dynamic> data) {
  final name = data['name'];
  final foods = data['foods'];
  final hasLocalizedMealName = name is Map && name['en'] is String && name['hr'] is String;
  final hasLocalizedFoods = foods is List && foods.any(hasLocalizedFoodText);

  if (!hasLocalizedMealName && !hasLocalizedFoods) {
    return null;
  }

  return {
    'name': name is Map ? Map<String, dynamic>.from(name) : name,
    'emoji': data['emoji'],
    'color': data['color'],
    'nutrition': data['nutrition'],
    'foods': foods,
  };
}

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

    final localizedName = getLocalizedString(
      data['name'],
      languageCode: languageCode,
    );
    final hasLocalizedName = data['name'] is Map && localizedName != null;

    return Meal.fromMap(
      hasLocalizedName ? {...data, 'name': localizedName} : data,
      id: document.id,
      mealDateTime: (data['mealDateTime'] as Timestamp).toDate(),
      originalText: data['originalText'] as String?,
      isLoading: data['isLoading'] as bool,
      errors: (data['errors'] as List?)?.map(parseMealError).whereType<MealError>().toList(),
      imageStoragePath: data['imageStoragePath'] as String?,
      imageBlurHash: data['imageBlurHash'] as String?,
      localizedData: getCompactLocalizedMealData(data),
      parseFood: (food) => parseLocalizedFood(food, languageCode: languageCode),
    );
  } catch (error) {
    log(
      'Parsing meal ${document.id} failed',
      error: error,
    );
    return null;
  }
}
