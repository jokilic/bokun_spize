import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/meal/meal.dart';
import '../theme/extensions.dart';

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
  null => PhosphorIconsBold.forkKnife,
};

/// Return the theme color for the meal type
Color getMealTypeIconColor(
  MealType? mealType, {
  required BuildContext context,
}) => switch (mealType) {
  MealType.balanced => context.colors.account,
  MealType.highProtein => context.colors.protein,
  MealType.sugary => context.colors.carbs,
  MealType.highSodium => context.colors.delete,
  MealType.highSaturatedFat => context.colors.fat,
  MealType.lowFiber => context.colors.carbs,
  MealType.mixed => context.colors.account,
  MealType.alcoholicDrink => context.colors.delete,
  MealType.unsweetenedDrink => context.colors.account,
  null => context.colors.text,
};
