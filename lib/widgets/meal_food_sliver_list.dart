import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import '../constants/durations.dart';
import '../models/meal/food.dart';
import 'bokun_spize_animated_sliver_list.dart';

class MealFoodSliverList extends WatchingWidget {
  final List<Food> foods;
  final int firstStep;
  final IndexedWidgetBuilder itemBuilder;

  const MealFoodSliverList({
    required this.foods,
    required this.firstStep,
    required this.itemBuilder,
  });

  @override
  Widget build(BuildContext context) {
    final entranceStart = createOnce(
      () => WidgetsBinding.instance.currentFrameTimeStamp,
    );
    final delays = createOnce(
      () => {
        for (final (index, food) in foods.indexed) ObjectKey(food): BokunSpizeDurations.stateTransitionStagger * (firstStep + index),
      },
    );

    return SliverList.builder(
      itemCount: foods.length,
      findChildIndexCallback: (key) {
        final index = foods.indexWhere(
          (food) => ObjectKey(food) == key,
        );
        return index == -1 ? null : index;
      },
      itemBuilder: (context, index) {
        final key = ObjectKey(
          foods[index],
        );

        final delay = delays[key];
        final elapsed = WidgetsBinding.instance.currentFrameTimeStamp - entranceStart;
        final tile = itemBuilder(context, index);

        return KeyedSubtree(
          key: key,
          child: delay == null || elapsed >= delay + BokunSpizeDurations.animation
              ? tile
              : Animate(
                  delay: elapsed < delay ? delay - elapsed : Duration.zero,
                  effects: BokunSpizeAnimatedSliverList.shortSlideEffects,
                  child: tile,
                ),
        );
      },
    );
  }
}
