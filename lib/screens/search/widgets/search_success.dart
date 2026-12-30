import 'package:material_ui/material_ui.dart';

import '../../../models/meal/meal.dart';
import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'search_list_tile.dart';

class SearchSuccess extends StatelessWidget {
  final bool showImages;
  final List<Meal> meals;
  final Function(Meal meal) onPressed;
  final Function(Meal meal) onEditPressed;
  final Future<bool> Function(Meal meal) onDeletePressed;
  final Function(Meal meal) onDeleted;
  final Function(Meal meal) onCopyPressed;

  const SearchSuccess({
    required this.showImages,
    required this.meals,
    required this.onPressed,
    required this.onEditPressed,
    required this.onDeletePressed,
    required this.onDeleted,
    required this.onCopyPressed,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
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

      return SearchListTile(
        onPressed: () => onPressed(meal),
        onEditPressed: () => onEditPressed(meal),
        onDeletePressed: () => onDeletePressed(meal),
        onDeleted: () => onDeleted(meal),
        onCopyPressed: () => onCopyPressed(meal),
        meal: meal,
        index: index,
        showImages: showImages,
      );
    },
  );
}
