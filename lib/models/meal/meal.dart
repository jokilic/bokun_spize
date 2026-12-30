import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../util/color.dart';
import '../../util/typedefs.dart';
import '../localized_value.dart';
import 'food.dart';
import 'meal_metadata.dart';
import 'nutrition.dart';

enum MealType {
  balanced,
  mixed,
  highProtein,
  highCarbs,
  highUnsaturatedFat,
  highFiber,
  lowFiber,
  fruitRich,
  vegetableRich,
  highSugar,
  highSodium,
  highSaturatedFat,
  calorieDense,
  alcoholicDrink,
  caffeinatedDrink,
  unsweetenedDrink,
  sweetenedDrink,
  sugarFreeDrink,
  fruitJuice,
}

/// Keeps the original translations and color alongside the displayed meal
typedef LocalizedMealData = ({LocalizedText? name, String? color});

class Meal {
  static const maximumFoods = 100;

  final String id;
  final String? name;
  final String? emoji;
  final Color? color;
  final DateTime mealDateTime;
  final Nutrition? nutrition;
  final List<Food>? foods;
  final MealSummary? mealSummary;
  final String? originalText;
  final bool isLoading;
  final DateTime? createdAt;
  final List<MealErrorType>? errors;
  final String? imageStoragePath;
  final String? imageBlurHash;
  final MealMetadata metadata;
  final LocalizedMealData? localizedData;

  Meal({
    required this.id,
    required this.mealDateTime,
    required this.isLoading,
    required this.metadata,
    this.createdAt,
    this.originalText,
    this.name,
    this.emoji,
    this.color,
    this.nutrition,
    this.foods,
    this.mealSummary,
    this.errors,
    this.imageStoragePath,
    this.imageBlurHash,
    this.localizedData,
  });

  Meal copyWith({
    String? id,
    String? name,
    String? emoji,
    Color? color,
    DateTime? mealDateTime,
    Nutrition? nutrition,
    List<Food>? foods,
    String? originalText,
    bool? isLoading,
    List<MealErrorType>? errors,
    String? imageStoragePath,
    String? imageBlurHash,
    MealMetadata? metadata,
    LocalizedMealData? localizedData,
  }) => Meal(
    id: id ?? this.id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    color: color ?? this.color,
    mealDateTime: mealDateTime ?? this.mealDateTime,
    nutrition: nutrition ?? this.nutrition,
    foods: foods ?? this.foods,
    mealSummary: mealSummary,
    originalText: originalText ?? this.originalText,
    isLoading: isLoading ?? this.isLoading,
    createdAt: createdAt,
    errors: errors ?? this.errors,
    imageStoragePath: imageStoragePath ?? this.imageStoragePath,
    imageBlurHash: imageBlurHash ?? this.imageBlurHash,
    metadata: metadata ?? this.metadata,
    localizedData: localizedData ?? this.localizedData,
  );

  /// Reads a stored meal and resolves translated fields in the active language
  factory Meal.fromMap(
    Map<String, dynamic> map, {
    required String id,
    required String languageCode,
  }) {
    final translatedName = parseLocalizedText(map['name']);
    final foods = (map['foods'] as List?)?.map((food) => Food.tryFromMap(food, languageCode: languageCode)).whereType<Food>().toList();
    final localized = translatedName != null || (foods?.any((food) => food.localizedData != null) ?? false);
    return Meal(
      id: id,
      name: translatedName?.forLanguage(languageCode) ?? map['name'] as String?,
      emoji: map['emoji'],
      color: map['color'] != null ? colorFromHex(map['color']) : null,
      mealDateTime: (map['mealDateTime'] as Timestamp).toDate(),
      nutrition: map['nutrition'] != null
          ? Nutrition.fromMap(
              map['nutrition'] as Map<String, dynamic>,
            )
          : null,
      foods: foods,
      mealSummary: switch (map['mealSummary']) {
        {'en': final String en, 'hr': final String hr, 'mealType': final mealType} => (
          en: en,
          hr: hr,
          mealType: MealType.values.asNameMap()[mealType],
        ),
        _ => null,
      },
      originalText: map['originalText'] as String?,
      isLoading: map['isLoading'] as bool,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      errors: (map['errors'] as List?)?.map(parseMealError).whereType<MealErrorType>().toList(),
      imageStoragePath: map['imageStoragePath'] as String?,
      imageBlurHash: map['imageBlurHash'] as String?,
      metadata: parseMealMetadata(map),
      localizedData: localized ? (name: translatedName, color: map['color'] as String?) : null,
    );
  }

  /// Reads recognized error codes from stored meal errors
  static MealErrorType? parseMealError(Object? value) => switch (value) {
    {'code': final String code} => MealErrorType.fromCode(code),
    _ => null,
  };

  /// Exports meal timestamps as ISO dates
  String toJson() {
    final data = toLocalizedMap();

    return json.encode({
      ...data,
      'mealDateTime': mealDateTime.toIso8601String(),
      if (createdAt case final entryTime?) 'createdAt': entryTime.toIso8601String(),
      'metadata': metadata.toMap(forJson: true),
    });
  }

  /// Serializes meal fields and stores each error by its code
  Map<String, dynamic> toMap({bool preserveLocalizedData = false}) {
    final original = preserveLocalizedData ? localizedData : null;
    return {
      'id': id,
      'name': original?.name?.toTextMap() ?? name,
      'emoji': emoji,
      'color': original?.color ?? (color != null ? colorToHex(color!) : null),
      'mealDateTime': Timestamp.fromDate(mealDateTime),
      if (createdAt case final entryTime?) 'createdAt': Timestamp.fromDate(entryTime),
      'nutrition': nutrition?.toMap(),
      'foods': foods?.map((food) => original == null ? food.toMap() : food.toLocalizedMap()).toList(),
      if (mealSummary case final summary?)
        'mealSummary': {
          'en': summary.en,
          'hr': summary.hr,
          'mealType': summary.mealType?.name,
        },
      'originalText': originalText,
      'isLoading': isLoading,
      'errors': errors?.map((error) => {'code': error.code}).toList(),
      'imageStoragePath': imageStoragePath,
      'imageBlurHash': imageBlurHash,
      'metadata': metadata.toMap(),
    };
  }

  /// Encodes translations alongside the current food and nutrition values
  Map<String, dynamic> toLocalizedMap() => toMap(preserveLocalizedData: true);

  /// Uses the server creation time for new meals and copies
  Map<String, dynamic> toCreateMap({required bool preserveLocalizedData}) => {
    ...toMap(preserveLocalizedData: preserveLocalizedData),
    'createdAt': FieldValue.serverTimestamp(),
  };

  /// Preserves creation time and clears any obsolete summary
  Map<String, dynamic> toUpdateMap({required bool isEdit}) => toLocalizedMap()
    ..remove('createdAt')
    ..putIfAbsent('mealSummary', FieldValue.delete)
    ..addAll({if (isEdit) 'metadata': metadata.toEditMap()});

  /// Changes only the meal time and edit metadata
  Map<String, dynamic> toDateTimeUpdateMap(DateTime dateTime) => {
    'mealDateTime': Timestamp.fromDate(dateTime),
    'metadata': metadata.toEditMap(),
  };

  /// Drops the original name translations when the user renames the meal
  LocalizedMealData? getEditedLocalizedData({required String editedName}) {
    final original = localizedData;
    if (original == null) {
      return null;
    }
    return (
      name: editedName.trim() == (name?.trim() ?? '') ? original.name : null,
      color: original.color,
    );
  }

  MealSummary? getEditedMealSummary({
    required Nutrition? editedNutrition,
    required List<Food>? editedFoods,
  }) {
    if (mealSummary == null || editedNutrition != nutrition) {
      return null;
    }

    final previousFoods = (foods ?? const <Food>[]).map(getFoodComposition).toList();
    final updatedFoods = (editedFoods ?? const <Food>[]).map(getFoodComposition).toList();

    return listEquals(previousFoods, updatedFoods) ? mealSummary : null;
  }

  ({String name, double quantity, String unit, Nutrition nutrition}) getFoodComposition(Food food) => (
    name: food.name.trim().toLowerCase(),
    quantity: food.quantity,
    unit: food.unit.trim(),
    nutrition: food.nutrition,
  );

  @override
  String toString() =>
      'Meal(id: $id, name: $name, emoji: $emoji, mealDateTime: $mealDateTime, nutrition: $nutrition, foods: $foods, originalText: $originalText, isLoading: $isLoading, createdAt: $createdAt, errors: $errors, imageStoragePath: $imageStoragePath, imageBlurHash: $imageBlurHash, metadata: $metadata, localizedData: $localizedData)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Meal &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          emoji == other.emoji &&
          mealDateTime == other.mealDateTime &&
          nutrition == other.nutrition &&
          foods == other.foods &&
          mealSummary == other.mealSummary &&
          originalText == other.originalText &&
          isLoading == other.isLoading &&
          createdAt == other.createdAt &&
          errors == other.errors &&
          imageStoragePath == other.imageStoragePath &&
          imageBlurHash == other.imageBlurHash &&
          metadata == other.metadata &&
          localizedData == other.localizedData;

  @override
  int get hashCode =>
      id.hashCode ^
      name.hashCode ^
      emoji.hashCode ^
      mealDateTime.hashCode ^
      nutrition.hashCode ^
      foods.hashCode ^
      mealSummary.hashCode ^
      originalText.hashCode ^
      isLoading.hashCode ^
      createdAt.hashCode ^
      errors.hashCode ^
      imageStoragePath.hashCode ^
      imageBlurHash.hashCode ^
      metadata.hashCode ^
      localizedData.hashCode;
}
