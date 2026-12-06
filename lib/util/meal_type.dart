import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/meal/meal.dart';

/// Return the meal type title in the active app language
String getMealTypeTitle(MealType? mealType) => tr('mealTypes.${mealType?.name ?? 'unknown'}');

/// Return the icon for the meal type
IconData getMealTypeIcon(MealType? mealType) => switch (mealType) {
  MealType.balanced => PhosphorIconsBold.scales,
  MealType.highProtein => PhosphorIconsBold.barbell,
  MealType.sugary => PhosphorIconsBold.cookie,
  MealType.highSodium => PhosphorIconsBold.warningCircle,
  MealType.highSaturatedFat => PhosphorIconsBold.dropHalf,
  MealType.lowFiber => PhosphorIconsBold.grainsSlash,
  MealType.mixed => PhosphorIconsBold.forkKnife,
  MealType.alcoholicDrink => PhosphorIconsBold.wine,
  MealType.unsweetenedDrink => PhosphorIconsBold.drop,
  MealType.highFiber => PhosphorIconsBold.grains,
  MealType.sweetenedDrink => PhosphorIconsBold.pintGlass,
  MealType.fruitJuice => PhosphorIconsBold.orangeSlice,
  MealType.caffeinatedDrink => PhosphorIconsBold.lightning,
  null => PhosphorIconsBold.forkKnife,
};
