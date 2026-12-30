import 'package:material_ui/material_ui.dart';

import '../../../models/meal/meal.dart';
import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'meals_list_tile.dart';

class MealsSuccess extends StatelessWidget {
  final List<Meal> meals;
  final Function(Meal meal) onPressed;
  final Function(Meal meal) onEditPressed;
  final Function(Meal meal) onDeletePressed;
  final Function(Meal meal) onCopyPressed;
  final bool showImages;

  const MealsSuccess({
    required this.meals,
    required this.onPressed,
    required this.onEditPressed,
    required this.onDeletePressed,
    required this.onCopyPressed,
    required this.showImages,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    staggerOffset: 1,
    itemCount: meals.length,
    itemKey: (index) => ValueKey(
      meals[index].id,
    ),
    findChildIndexCallback: (key) {
      final index = meals.indexWhere(
        (meal) => ValueKey(meal.id) == key,
      );
      return index == -1 ? null : index;
    },
    itemBuilder: (context, index) {
      final meal = meals[index];

      return MealsListTile(
        onPressed: () => onPressed(meal),
        onEditPressed: () => onEditPressed(meal),
        onDeletePressed: () => onDeletePressed(meal),
        onCopyPressed: () => onCopyPressed(meal),
        meal: meal,
        index: index,
        showImages: showImages,
      );
    },
  );
}
