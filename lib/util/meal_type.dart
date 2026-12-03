import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../models/meal/meal.dart';
import '../theme/extensions.dart';

// TODO: Return proper value here (localize values to have 'en' and 'hr')
String getMealTypeTitle(MealType? mealType) => switch (mealType) {
  MealType.balanced => 'something here',
  MealType.highProtein => 'something here',
  MealType.sugary => 'something here',
  MealType.highSodium => 'something here',
  MealType.highSaturatedFat => 'something here',
  MealType.lowFiber => 'something here',
  MealType.mixed => 'something here',
  MealType.alcoholicDrink => 'something here',
  MealType.unsweetenedDrink => 'something here',
  _ => 'something here',
};

// TODO: Return proper PhosphorIcon here
IconData getMealTypeIcon(MealType? mealType) => switch (mealType) {
  MealType.balanced => PhosphorIconsBold.warningOctagon,
  MealType.highProtein => PhosphorIconsBold.warningOctagon,
  MealType.sugary => PhosphorIconsBold.warningOctagon,
  MealType.highSodium => PhosphorIconsBold.warningOctagon,
  MealType.highSaturatedFat => PhosphorIconsBold.warningOctagon,
  MealType.lowFiber => PhosphorIconsBold.warningOctagon,
  MealType.mixed => PhosphorIconsBold.warningOctagon,
  MealType.alcoholicDrink => PhosphorIconsBold.warningOctagon,
  MealType.unsweetenedDrink => PhosphorIconsBold.warningOctagon,
  _ => PhosphorIconsBold.warningOctagon,
};

// TODO: Return proper color here between context.colors.delete, protein, carbs, fat and account
Color getMealTypeIconColor(
  MealType? mealType, {
  required BuildContext context,
}) => switch (mealType) {
  MealType.balanced => context.colors.fat,
  MealType.highProtein => context.colors.fat,
  MealType.sugary => context.colors.fat,
  MealType.highSodium => context.colors.fat,
  MealType.highSaturatedFat => context.colors.fat,
  MealType.lowFiber => context.colors.fat,
  MealType.mixed => context.colors.fat,
  MealType.alcoholicDrink => context.colors.fat,
  MealType.unsweetenedDrink => context.colors.fat,
  _ => context.colors.text,
};
