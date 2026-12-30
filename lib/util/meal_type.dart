import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/meal/meal.dart';

/// Return the meal type title in the active app language
String getMealTypeTitle(MealType? mealType) => tr('mealTypes.${mealType?.name ?? 'unknown'}');

/// Return the icon for the meal type
IconData getMealTypeIcon(MealType? mealType) => switch (mealType) {
  MealType.balanced => PhosphorIconsBold.scales,
  MealType.mixed => PhosphorIconsBold.forkKnife,
  MealType.highProtein => PhosphorIconsBold.barbell,
  MealType.highCarbs => PhosphorIconsBold.bread,
  MealType.highUnsaturatedFat => PhosphorIconsBold.avocado,
  MealType.highFiber => PhosphorIconsBold.grains,
  MealType.lowFiber => PhosphorIconsBold.grainsSlash,
  MealType.fruitRich => PhosphorIconsBold.cherries,
  MealType.vegetableRich => PhosphorIconsBold.carrot,
  MealType.highSugar => PhosphorIconsBold.cookie,
  MealType.highSodium => PhosphorIconsBold.warningCircle,
  MealType.highSaturatedFat => PhosphorIconsBold.dropHalf,
  MealType.calorieDense => PhosphorIconsBold.fire,
  MealType.alcoholicDrink => PhosphorIconsBold.wine,
  MealType.caffeinatedDrink => PhosphorIconsBold.lightning,
  MealType.unsweetenedDrink => PhosphorIconsBold.drop,
  MealType.sweetenedDrink => PhosphorIconsBold.pintGlass,
  MealType.sugarFreeDrink => PhosphorIconsBold.dropSlash,
  MealType.fruitJuice => PhosphorIconsBold.orangeSlice,
  null => PhosphorIconsBold.forkKnife,
};
