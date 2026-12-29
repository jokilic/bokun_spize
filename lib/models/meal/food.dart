import 'package:material_ui/material_ui.dart';

import '../../util/color.dart';
import '../../util/crashlytics.dart';
import '../localized_value.dart';
import 'nutrition.dart';

/// Retains the original display values so edits only replace the changed translations
typedef LocalizedFoodData = ({
  String name,
  String unit,
  LocalizedText? translatedName,
  LocalizedText? translatedUnit,
  String? color,
});

class Food {
  final String name;
  final double quantity;
  final String unit;
  final Nutrition nutrition;
  final String? emoji;
  final Color? color;
  final LocalizedFoodData? localizedData;

  Food({
    required this.name,
    required this.quantity,
    required this.unit,
    required this.nutrition,
    this.emoji,
    this.color,
    this.localizedData,
  });

  Food copyWith({
    String? name,
    double? quantity,
    String? unit,
    Nutrition? nutrition,
    String? emoji,
    Color? color,
  }) => Food(
    name: name ?? this.name,
    quantity: quantity ?? this.quantity,
    unit: unit ?? this.unit,
    nutrition: nutrition ?? this.nutrition,
    emoji: emoji ?? this.emoji,
    color: color ?? this.color,
    localizedData: localizedData,
  );

  /// Reads plain, bilingual and partially edited food entries
  factory Food.fromMap(Map<String, dynamic> map, {String languageCode = 'en'}) {
    final translatedName = parseLocalizedText(map['name']);
    final translatedUnit = parseLocalizedText(map['unit']);
    final name = translatedName?.forLanguage(languageCode) ?? map['name'] as String;
    final unit = translatedUnit?.forLanguage(languageCode) ?? map['unit'] as String;
    final color = map['color'] as String?;

    return Food(
      name: name,
      quantity: (map['quantity'] as num).toDouble(),
      unit: unit,
      nutrition: Nutrition.fromMap(map['nutrition'] as Map<String, dynamic>),
      emoji: map['emoji'] as String?,
      color: color == null ? null : colorFromHex(color),
      localizedData: translatedName == null && translatedUnit == null
          ? null
          : (
              name: name,
              unit: unit,
              translatedName: translatedName,
              translatedUnit: translatedUnit,
              color: color,
            ),
    );
  }

  /// Skips malformed foods without discarding the entire meal
  static Food? tryFromMap(Object? value, {String languageCode = 'en'}) {
    try {
      if (value is! Map) {
        throw const FormatException('Invalid food document');
      }
      return Food.fromMap(
        Map<String, dynamic>.from(value),
        languageCode: languageCode,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'parse_food',
      );

      return null;
    }
  }

  /// Encodes the displayed food values
  Map<String, dynamic> toMap() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'nutrition': nutrition.toMap(),
    'emoji': emoji,
    'color': color != null ? colorToHex(color!) : null,
  };

  /// Preserves translations for fields the user left unchanged
  Map<String, dynamic> toLocalizedMap() {
    final original = localizedData;
    if (original == null) {
      return toMap();
    }

    return {
      ...toMap(),
      'color': original.color,
      if (name.trim() == original.name.trim()) 'name': original.translatedName?.toTextMap() ?? original.name,
      if (unit.trim() == original.unit.trim()) 'unit': original.translatedUnit?.toTextMap() ?? original.unit,
    };
  }

  @override
  String toString() => 'Food(name: $name, quantity: $quantity, unit: $unit, nutrition: $nutrition, emoji: $emoji, color: $color)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Food &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          quantity == other.quantity &&
          unit == other.unit &&
          nutrition == other.nutrition &&
          emoji == other.emoji &&
          color == other.color;

  @override
  int get hashCode => name.hashCode ^ quantity.hashCode ^ unit.hashCode ^ nutrition.hashCode ^ emoji.hashCode ^ color.hashCode;
}
