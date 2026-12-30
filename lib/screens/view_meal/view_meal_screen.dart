import 'dart:developer';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/constants.dart';
import '../../constants/durations.dart';
import '../../models/meal/meal.dart';
import '../../theme/extensions.dart';
import '../../util/color.dart';
import '../../util/date_time.dart';
import '../../util/format.dart';
import '../../util/haptics.dart';
import '../../util/meal_type.dart';
import '../../util/spacing.dart';
import '../../widgets/animated_digit_widget.dart';
import '../../widgets/animated_nutrition_bar.dart';
import '../../widgets/meal_food_sliver_list.dart';
import '../../widgets/meal_image.dart';
import '../../widgets/text_field_widget.dart';
import 'widgets/view_meal_food_list_tile.dart';
import 'widgets/view_meal_summary_card.dart';

class ViewMealScreen extends WatchingWidget {
  final Meal passedMeal;
  final Function() onDeletePressed;
  final Function() onEditPressed;
  final Function() onCopyPressed;

  const ViewMealScreen({
    required this.passedMeal,
    required this.onDeletePressed,
    required this.onEditPressed,
    required this.onCopyPressed,
  });

  @override
  Widget build(BuildContext context) {
    log('Meal -> $passedMeal');

    final mealName = passedMeal.name ?? passedMeal.originalText ?? '--';
    final mealDateTime = passedMeal.mealDateTime;

    final emoji = passedMeal.emoji;
    final imageStoragePath = passedMeal.imageStoragePath;

    final nutrition = passedMeal.nutrition;
    final foods = passedMeal.foods;
    final mealSummary = passedMeal.mealSummary;
    final hasFoods = foods != null && foods.isNotEmpty;

    final originalText = passedMeal.originalText;

    final calories = nutrition?.calories.round() ?? 0;
    final protein = nutrition?.protein ?? 0.0;
    final carbs = nutrition?.carbs ?? 0.0;
    final fat = nutrition?.fat ?? 0.0;

    // Use the same visible macros for the bar segments and their labels
    final macros = [
      if (protein > 0)
        (
          label: 'protein',
          value: protein,
          color: context.colors.protein,
        ),
      if (carbs > 0)
        (
          label: 'carbs',
          value: carbs,
          color: context.colors.carbs,
        ),
      if (fat > 0)
        (
          label: 'fats',
          value: fat,
          color: context.colors.fat,
        ),
    ];
    final hasNutrition = calories > 0 || macros.isNotEmpty;

    final summaryStaggerStep = hasNutrition ? 6 : 4;
    final foodsStaggerStep = summaryStaggerStep + (mealSummary == null ? 0 : 2);
    final originalTextStaggerStep = foodsStaggerStep + (hasFoods ? 1 + foods.length : 0);

    final hasError = passedMeal.errors?.isNotEmpty ?? false;

    final date = getDateString(
      date: mealDateTime,
      dateFormat: 'EEEE, dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    final time = getDateString(
      date: mealDateTime,
      dateFormat: 'HH:mm',
      useTodayYesterdayTomorrow: false,
      languageCode: context.locale.languageCode,
    );

    final primaryColor =
        passedMeal.color ??
        getCalorieValueColor(
          nutrition: passedMeal.nutrition,
          context: context,
        );

    final imageBackgroundColor = hasError ? context.colors.delete : primaryColor;

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(),
          slivers: [
            ///
            /// IMAGE & ROUNDED TOP
            ///
            SliverToBoxAdapter(
              child: Stack(
                children: [
                  ///
                  /// IMAGE OR EMOJI
                  ///
                  Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 10),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: imageStoragePath != null
                        ? MealImage(
                            imageStoragePath: imageStoragePath,
                            imageBlurHash: passedMeal.imageBlurHash,
                            height: 240,
                            width: double.infinity,
                            errorWidget: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(listTileRadius),
                              ),
                              height: 240,
                              width: double.infinity,
                              child: PhosphorIcon(
                                PhosphorIconsBold.selectionSlash,
                                size: 56,
                                color: context.colors.delete,
                              ),
                            ),
                          )
                        : Container(
                            height: 240,
                            width: double.infinity,
                            color: imageBackgroundColor,
                            child: hasError
                                ? PhosphorIcon(
                                    PhosphorIconsBold.warningOctagon,
                                    color: context.colors.buttonText,
                                    size: 80,
                                  )
                                : emoji != null
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      emoji,
                                      style: context.textStyles.largeEmoji,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                                  )
                                : PhosphorIcon(
                                    PhosphorIconsBold.bowlFood,
                                    color: context.colors.buttonText,
                                    size: 80,
                                  ),
                          ),
                  ),

                  ///
                  /// ROUNDED TOP
                  ///
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: context.colors.scaffoldBackground,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(listTileRadius),
                        ),
                      ),
                    ),
                  ),

                  ///
                  /// BUTTONS
                  ///
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 24,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ///
                          /// MORE BUTTON
                          ///
                          ClipOval(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: 16,
                                sigmaY: 16,
                              ),
                              child: ColoredBox(
                                color: context.colors.listTileBackground.withValues(alpha: 0.5),
                                child: PopupMenuButton<VoidCallback>(
                                  menuPadding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 12,
                                  ),
                                  position: PopupMenuPosition.under,
                                  offset: const Offset(0, 8),
                                  elevation: 0,
                                  color: context.colors.listTileBackground,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  onOpened: withLightImpact,
                                  onSelected: (action) => action(),
                                  itemBuilder: (context) => [
                                    ///
                                    /// COPY
                                    ///
                                    PopupMenuItem<VoidCallback>(
                                      value: () {
                                        Navigator.of(context).pop();
                                        onCopyPressed();
                                      },
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          PhosphorIcon(
                                            PhosphorIconsBold.copy,
                                            color: context.colors.protein,
                                            size: 26,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'viewMealCopy'.tr(),
                                              style: context.textStyles.secondaryAction,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    ///
                                    /// EDIT
                                    ///
                                    PopupMenuItem<VoidCallback>(
                                      value: () {
                                        Navigator.of(context).pop();
                                        onEditPressed();
                                      },
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          PhosphorIcon(
                                            PhosphorIconsBold.pencilSimple,
                                            color: context.colors.carbs,
                                            size: 26,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'edit'.tr(),
                                              style: context.textStyles.secondaryAction,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    ///
                                    /// DELETE
                                    ///
                                    PopupMenuItem<VoidCallback>(
                                      value: () {
                                        Navigator.of(context).pop();
                                        onDeletePressed();
                                      },
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          PhosphorIcon(
                                            PhosphorIconsBold.trash,
                                            color: context.colors.delete,
                                            size: 26,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'viewMealDelete'.tr(),
                                              style: context.textStyles.secondaryAction,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.dotsThreeOutline,
                                    size: 22,
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: context.colors.text,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          ///
                          /// CLOSE BUTTON
                          ///
                          ClipOval(
                            child: BackdropFilter(
                              filter: ImageFilter.blur(
                                sigmaX: 16,
                                sigmaY: 16,
                              ),
                              child: ColoredBox(
                                color: context.colors.listTileBackground.withValues(alpha: 0.5),
                                child: IconButton(
                                  onPressed: () => withLightImpact(Navigator.of(context).pop),
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.x,
                                    size: 22,
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    backgroundColor: Colors.transparent,
                                    foregroundColor: context.colors.text,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            ///
            /// TITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 2,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Text(
                      mealName,
                      style: context.textStyles.screenTitle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 4),
            ),

            ///
            /// SUBTITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 3,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Text.rich(
                    TextSpan(
                      text: date,
                      children: [
                        WidgetSpan(
                          child: PhosphorIcon(
                            PhosphorIconsBold.dotOutline,
                            size: 16,
                            color: context.colors.text,
                          ),
                        ),
                        TextSpan(
                          text: time,
                        ),
                      ],
                    ),
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
            ),

            if (hasNutrition) ...[
              ///
              /// NUTRITION TITLE
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * 4,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Text(
                      'nutritionalValues'.tr(),
                      style: context.textStyles.sectionTitle,
                    ),
                  ),
                ),
              ),

              ///
              /// CALORIES & NUTRITION
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * 5,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 12),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(listTileRadius),
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ///
                          /// CALORIES
                          ///
                          if (calories > 0)
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 4,
                              children: [
                                ///
                                /// VALUE
                                ///
                                AnimatedDigitWidget(
                                  value: calories,
                                  loop: false,
                                  curve: Curves.easeIn,
                                  textStyle: context.textStyles.expandedAppBarPrimaryValue.copyWith(
                                    color: context.colors.protein,
                                  ),
                                ),

                                ///
                                /// UNIT
                                ///
                                Transform.translate(
                                  offset: const Offset(0, 8),
                                  child: Text(
                                    'caloriesUnit'.tr(),
                                    style: context.textStyles.expandedAppBarValueUnit,
                                  ),
                                ),
                              ],
                            ),
                          if (macros.isNotEmpty) ...[
                            if (calories > 0) const SizedBox(height: 4),

                            /// Divide the available width between the visible macros by weight
                            Row(
                              spacing: 18,
                              children: [
                                for (final macro in macros)
                                  Expanded(
                                    flex: macro.value.round() > 0 ? macro.value.round() : 1,
                                    child: LayoutBuilder(
                                      builder: (context, constraints) => AnimatedNutritionBar(
                                        height: nutritionValuesHeight * 1.5,
                                        width: constraints.maxWidth,
                                        progress: 1,
                                        color: macro.color,
                                        backgroundColor: context.colors.scaffoldBackground,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 9),

                            // Keep the labels in the same order as the bars
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                for (final macro in macros)
                                  Flexible(
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 10.5,
                                          width: 10.5,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: macro.color,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                macro.label.tr().toUpperCase(),
                                                style: context.textStyles.expandedAppBarNutritionLabel,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              buildNutritionValue(context, value: macro.value),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],

            if (mealSummary != null) ...[
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),

              ///
              /// MEAL SUMMARY TITLE
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * summaryStaggerStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Text(
                      'viewMealSummaryTitle'.tr(),
                      style: context.textStyles.sectionTitle,
                    ),
                  ),
                ),
              ),

              ///
              /// MEAL SUMMARY
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * (summaryStaggerStep + 1),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: ViewMealSummaryCard(
                      summary: mealSummary,
                      icon: getMealTypeIcon(mealSummary.mealType),
                      color: imageBackgroundColor,
                      title: getMealTypeTitle(mealSummary.mealType),
                    ),
                  ),
                ),
              ),
            ],

            if (hasFoods) ...[
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),

              ///
              /// FOODS TITLE
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * foodsStaggerStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Text(
                      'foods'.tr(),
                      style: context.textStyles.sectionTitle,
                    ),
                  ),
                ),
              ),

              ///
              /// FOODS
              ///
              MealFoodSliverList(
                foods: foods,
                firstStep: foodsStaggerStep + 1,
                itemBuilder: (context, index) => ViewMealFoodListTile(
                  food: foods[index],
                ),
              ),
            ],

            ///
            /// ORIGINAL TEXT TITLE
            ///
            if (originalText != null) ...[
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),

              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * originalTextStaggerStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Text(
                      'viewMealOriginalTextTitle'.tr(),
                      style: context.textStyles.sectionTitle,
                    ),
                  ),
                ),
              ),

              ///
              /// ORIGINAL TEXT TEXT FIELD
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * (originalTextStaggerStep + 1),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 8),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: TextFieldWidget(
                      readOnly: true,
                      minLines: 3,
                      maxLines: 3,
                      controller: TextEditingController(
                        text: originalText,
                      ),
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      title: 'viewMealOriginalTextTextField'.tr(),
                      textColor: context.colors.text,
                    ),
                  ),
                ),
              ),
            ],

            ///
            /// BOTTOM SPACING
            ///
            SliverToBoxAdapter(
              child: SizedBox(
                height: getBottomSpacing(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Preserve fractional grams when animating a macro value
  Widget buildNutritionValue(
    BuildContext context, {
    required double value,
  }) {
    final formattedValue = formatNutritionValue(value)!;
    final decimalIndex = formattedValue.indexOf('.');

    return AnimatedDigitWidget(
      value: num.parse(formattedValue),
      fractionDigits: decimalIndex < 0 ? 0 : formattedValue.length - decimalIndex - 1,
      suffix: 'gramUnit'.tr(),
      loop: false,
      curve: Curves.easeIn,
      textStyle: context.textStyles.expandedAppBarNutritionValue,
    );
  }
}
