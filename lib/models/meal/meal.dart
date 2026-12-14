import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../util/color.dart';
import '../../util/typedefs.dart';
import 'food.dart';
import 'meal_metadata.dart';
import 'nutrition.dart';

enum MealType {
  balanced,
  highProtein,
  sugary,
  highSodium,
  highSaturatedFat,
  lowFiber,
  mixed,
  alcoholicDrink,
  unsweetenedDrink,
  highFiber,
  sweetenedDrink,
  fruitJuice,
  caffeinatedDrink,
}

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
  final List<MealError>? errors;
  final String? imageStoragePath;
  final String? imageBlurHash;
  final MealMetadata metadata;
  final Map<String, dynamic>? localizedData;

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
    List<MealError>? errors,
    String? imageStoragePath,
    String? imageBlurHash,
    MealMetadata? metadata,
    Map<String, dynamic>? localizedData,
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

  factory Meal.fromMap(
    Map<String, dynamic> map, {
    required String id,
    required DateTime mealDateTime,
    required String? originalText,
    required bool isLoading,
    required List<MealError>? errors,
    required String? imageStoragePath,
    required String? imageBlurHash,
    Map<String, dynamic>? localizedData,
    Food? Function(Object?) parseFood = Food.tryFromMap,
  }) => Meal(
    id: id,
    name: map['name'],
    emoji: map['emoji'],
    color: map['color'] != null ? colorFromHex(map['color']) : null,
    mealDateTime: mealDateTime,
    nutrition: map['nutrition'] != null
        ? Nutrition.fromMap(
            map['nutrition'] as Map<String, dynamic>,
          )
        : null,
    foods: (map['foods'] as List?)?.map(parseFood).whereType<Food>().toList(),
    mealSummary: switch (map['mealSummary']) {
      {'en': final String en, 'hr': final String hr, 'mealType': final mealType} => (
        en: en,
        hr: hr,
        mealType: MealType.values.asNameMap()[mealType],
      ),
      _ => null,
    },
    originalText: originalText,
    isLoading: isLoading,
    createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
    errors: errors,
    imageStoragePath: imageStoragePath,
    imageBlurHash: imageBlurHash,
    metadata: parseMealMetadata(map),
    localizedData: localizedData,
  );

  String toJson() {
    final data = localizedData == null ? toMap() : toLocalizedMap();

    return json.encode({
      ...data,
      'mealDateTime': mealDateTime.toIso8601String(),
      if (createdAt case final entryTime?) 'createdAt': entryTime.toIso8601String(),
      'metadata': metadata.toMap(forJson: true),
    });
  }

  /// Serializes meal fields, including the code and both translations of each error
  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'emoji': emoji,
    'color': color != null ? colorToHex(color!) : null,
    'mealDateTime': Timestamp.fromDate(mealDateTime),
    if (createdAt case final entryTime?) 'createdAt': Timestamp.fromDate(entryTime),
    'nutrition': nutrition?.toMap(),
    'foods': foods?.map((food) => food.toMap()).toList(),
    if (mealSummary case final summary?)
      'mealSummary': {
        'en': summary.en,
        'hr': summary.hr,
        'mealType': summary.mealType?.name,
      },
    'originalText': originalText,
    'isLoading': isLoading,
    'errors': errors
        ?.map(
          (error) => {
            if (error.code case final code?) 'code': code,
            'en': error.en,
            'hr': error.hr,
          },
        )
        .toList(),
    'imageStoragePath': imageStoragePath,
    'imageBlurHash': imageBlurHash,
    'metadata': metadata.toMap(),
  };

  Map<String, dynamic> toLocalizedMap() {
    final compactLocalizedData = localizedData;

    if (compactLocalizedData == null) {
      return toMap();
    }

    final data = toMap()
      ..remove('name')
      ..remove('emoji')
      ..remove('color')
      ..remove('nutrition')
      ..remove('foods');

    return {
      ...data,
      ...compactLocalizedData,
    };
  }

  Map<String, dynamic>? getEditedLocalizedData({
    required String editedName,
    required Nutrition? editedNutrition,
    required List<Food>? editedFoods,
  }) {
    final original = localizedData;

    if (original == null) {
      return null;
    }

    return {
      ...original,
      'name': editedName.trim() == (name?.trim() ?? '') ? original['name'] : editedName,
      'nutrition': editedNutrition?.toMap(),
      'foods': editedFoods?.map((food) => food.toLocalizedMap()).toList(),
    };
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
