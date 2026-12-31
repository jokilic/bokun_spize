import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/durations.dart';
import '../../models/user_metrics/user_metrics.dart';
import '../../services/firebase_service.dart';
import '../../services/remote_config_service.dart';
import '../../services/storage_service.dart';
import '../../services/subscriptions_service.dart';
import '../../theme/extensions.dart';
import '../../util/date_time.dart';
import '../../util/dependencies.dart';
import '../../util/haptics.dart';
import '../../util/spacing.dart';
import '../../util/tracking.dart';
import '../../widgets/animated_digit_widget.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/navigation_bar_widget.dart';
import '../search/search_screen.dart';
import '../view_meal/view_meal_screen.dart';
import 'meals_controller.dart';
import 'widgets/meals_app_bar.dart';
import 'widgets/meals_empty.dart';
import 'widgets/meals_error.dart';
import 'widgets/meals_loading.dart';
import 'widgets/meals_success.dart';

class MealsScreen extends WatchingStatefulWidget {
  @override
  State<MealsScreen> createState() => _MealsScreenState();
}

class _MealsScreenState extends State<MealsScreen> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final languageCode = context.locale.languageCode;

    registerIfNotInitialized<MealsController>(
      () => MealsController(
        firebase: getIt.get<FirebaseService>(),
        storage: getIt.get<StorageService>(),
        languageCode: languageCode,
      ),
      afterRegister: (controller) => controller.init(),
    ).updateLanguageCode(languageCode);
  }

  @override
  Widget build(BuildContext context) {
    final mealsController = getIt.get<MealsController>();
    final remoteConfig = getIt.get<RemoteConfigService>();
    final subscriptions = getIt.get<SubscriptionsService>();

    final (:requestedDate, :currentlyVisibleDate, :error, :isLoading, :meals) = watchPropertyValue(
      (controller) {
        final state = controller.value;

        return (
          requestedDate: state.requestedDate,
          currentlyVisibleDate: state.currentlyVisibleDate ?? state.requestedDate,
          error: state.error,
          isLoading: state.isLoading && state.currentlyVisibleDate == null,
          meals: state.meals,
        );
      },
      target: mealsController,
    );
    final (:aiMealsEnabled, :showImages) = watchPropertyValue(
      (service) => (
        aiMealsEnabled: service.value.aiMealsEnabled,
        showImages: service.value.showImageMealListTile,
      ),
      target: remoteConfig,
    );
    final (:isPlus, :remainingFreeAICalls, :offer, :hasDiscount) = watchPropertyValue(
      (service) => (
        isPlus: service.value.status == SubscriptionStatus.subscribed,
        remainingFreeAICalls: service.value.remainingFreeAICalls,
        offer: service.currentOffer,
        hasDiscount: service.hasDiscount,
      ),
      target: subscriptions,
    );

    /// Show infinity for Plus and the remaining weekly allowance for free accounts
    final showAllowanceBadge = isPlus || remainingFreeAICalls != null;
    final useRedAllowanceBadge = !isPlus && remainingFreeAICalls == 0;

    // TODO: Remove after testing
    /// Offer
    final metadata = offer?.metadata;
    final emoji = offer?.campaignEmoji;
    final title = offer?.campaignLabel(
      context.locale.languageCode,
    );

    final discount = offer?.discount;

    log('metadata -> $metadata');
    log('emoji -> $emoji');
    log('title -> $title');
    log('hasDiscount -> $hasDiscount');
    log('discount -> $discount');

    /// Localized `date` values
    final shortDayString = getDateString(
      date: currentlyVisibleDate,
      dateFormat: 'dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    final fullDayString = getDateString(
      date: currentlyVisibleDate,
      dateFormat: 'EEEE, dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    /// Listens to any changes in `userMetrics` from [Firebase]
    final userMetrics = watchStream<FirebaseService, UserMetrics?>(
      (firebaseService) => firebaseService.listenToUserMetrics(),
    ).data;

    /// Calculates total values for `List<Meals>`
    final currentCalories = meals.fold<double>(
      0,
      (total, meal) => total + (meal.nutrition?.calories ?? 0),
    );
    final currentProtein = meals.fold<double>(
      0,
      (total, meal) => total + (meal.nutrition?.protein ?? 0),
    );
    final currentCarbs = meals.fold<double>(
      0,
      (total, meal) => total + (meal.nutrition?.carbs ?? 0),
    );
    final currentFat = meals.fold<double>(
      0,
      (total, meal) => total + (meal.nutrition?.fat ?? 0),
    );

    return ColoredBox(
      color: context.colors.scaffoldBackground,
      child: Scaffold(
        bottomNavigationBar: NavigationBarWidget(),
        floatingActionButton: isLoading
            ? null
            : error != null
            ? Animate(
                effects: const [
                  FadeEffect(
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOut,
                  ),
                  MoveEffect(
                    begin: Offset(0, 18),
                    end: Offset.zero,
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOutCubic,
                  ),
                  ScaleEffect(
                    begin: Offset(0.985, 0.985),
                    end: Offset(1, 1),
                    alignment: Alignment.topCenter,
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOutCubic,
                  ),
                ],
                child: SizedBox(
                  height: fabSize,
                  width: fabSize,
                  child: FloatingActionButton(
                    heroTag: const ValueKey('meals-retry-fab'),
                    elevation: 0,
                    backgroundColor: context.colors.protein,
                    foregroundColor: context.colors.listTileBackground,
                    splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    shape: const CircleBorder(),
                    onPressed: () {
                      withLightImpact();
                      mealsController.retryMeals();
                    },
                    child: PhosphorIcon(
                      PhosphorIconsBold.arrowClockwise,
                      color: context.colors.buttonText,
                      size: 32,
                    ),
                  ),
                ),
              )
            : Animate(
                effects: const [
                  FadeEffect(
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOut,
                  ),
                  MoveEffect(
                    begin: Offset(0, 18),
                    end: Offset.zero,
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOutCubic,
                  ),
                  ScaleEffect(
                    begin: Offset(0.985, 0.985),
                    end: Offset(1, 1),
                    alignment: Alignment.topCenter,
                    duration: BokunSpizeDurations.stateTransition,
                    curve: Curves.easeOutCubic,
                  ),
                ],
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ///
                    /// ADD MANUAL MEAL
                    ///
                    SizedBox(
                      height: smallFabSize,
                      width: smallFabSize,
                      child: FloatingActionButton(
                        heroTag: const ValueKey('meals-add-meal-fab'),
                        elevation: 0,
                        backgroundColor: context.colors.protein,
                        foregroundColor: context.colors.listTileBackground,
                        splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                        hoverColor: Colors.transparent,
                        focusColor: Colors.transparent,
                        shape: const CircleBorder(),
                        onPressed: () {
                          withLightImpact();
                          mealsController.onAddManualMealPressed(
                            context,
                            passedMeal: null,
                            isCopyingMeal: false,
                          );
                        },
                        child: PhosphorIcon(
                          PhosphorIconsBold.pencilSimple,
                          color: context.colors.buttonText,
                          size: 24,
                        ),
                      ),
                    ),
                    if (aiMealsEnabled) const SizedBox(height: fabGap),

                    ///
                    /// ADD AI MEAL
                    ///
                    if (aiMealsEnabled)
                      SizedBox(
                        height: fabSize,
                        width: fabSize,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ///
                            /// BUTTON
                            ///
                            Positioned.fill(
                              child: FloatingActionButton(
                                heroTag: const ValueKey('meals-add-meal-fab'),
                                elevation: 0,
                                backgroundColor: context.colors.protein,
                                foregroundColor: context.colors.listTileBackground,
                                splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                                hoverColor: Colors.transparent,
                                focusColor: Colors.transparent,
                                shape: const CircleBorder(),
                                onPressed: () {
                                  withLightImpact();
                                  mealsController.onAddAIMealPressed(
                                    context,
                                    languageCode: context.locale.languageCode,
                                  );
                                },
                                child: PhosphorIcon(
                                  PhosphorIconsBold.sparkle,
                                  color: context.colors.buttonText,
                                  size: 32,
                                ),
                              ),
                            ),

                            ///
                            /// FREE AI CALLS
                            ///
                            Positioned(
                              top: -2,
                              right: 0,
                              child: IgnorePointer(
                                child: AnimatedOpacity(
                                  opacity: showAllowanceBadge ? 1 : 0,
                                  duration: BokunSpizeDurations.animation,
                                  curve: Curves.easeIn,
                                  child: Badge(
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.all(4),
                                    backgroundColor: useRedAllowanceBadge ? context.colors.delete : context.colors.protein,
                                    label: isPlus
                                        ? PhosphorIcon(
                                            PhosphorIconsBold.infinity,
                                            color: context.colors.buttonText,
                                            size: 16,
                                          )
                                        : AnimatedDigitWidget(
                                            value: remainingFreeAICalls ?? 0,
                                            loop: false,
                                            curve: Curves.easeIn,
                                            textStyle: context.textStyles.fabText.copyWith(
                                              color: context.colors.buttonText,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
        body: Animate(
          effects: const [
            FadeEffect(
              duration: BokunSpizeDurations.stateTransition,
              curve: Curves.easeOut,
            ),
            MoveEffect(
              begin: Offset(0, 18),
              end: Offset.zero,
              duration: BokunSpizeDurations.stateTransition,
              curve: Curves.easeOutCubic,
            ),
            ScaleEffect(
              begin: Offset(0.985, 0.985),
              end: Offset(1, 1),
              alignment: Alignment.topCenter,
              duration: BokunSpizeDurations.stateTransition,
              curve: Curves.easeOutCubic,
            ),
          ],
          child: SafeArea(
            bottom: false,
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(),
              slivers: [
                ///
                /// APP BAR
                ///
                MealsAppBar(
                  isLoading: isLoading,
                  onPressedPreviousDay: () {
                    withLightImpact();
                    mealsController.updateDate(
                      DateUtils.addDaysToDate(
                        requestedDate,
                        -1,
                      ),
                    );
                  },
                  onPressedDay: () {
                    withLightImpact();
                    mealsController.updateDateViaPicker(context);
                  },
                  onPressedNextDay: () {
                    withLightImpact();
                    mealsController.updateDate(
                      DateUtils.addDaysToDate(
                        requestedDate,
                        1,
                      ),
                    );
                  },
                  onSearchPressed: () {
                    track(
                      AnalyticsEvent.mealSearchOpened,
                    );

                    withLightImpact();
                    showBlurredModalBottomSheet(
                      sheet: SheetName.search,
                      context: context,
                      builder: (sheetContext) => SearchScreen(
                        languageCode: context.locale.languageCode,
                        onMealPressed: ({required meal, required onDeleted}) {
                          track(
                            AnalyticsEvent.mealSearchResultOpened,
                          );

                          track(
                            AnalyticsEvent.mealDetailsOpened,
                            parameters: {
                              'source': 'search',
                            },
                          );

                          withLightImpact();
                          showBlurredModalBottomSheet(
                            sheet: SheetName.viewMeal,
                            context: context,
                            builder: (viewMealContext) => ViewMealScreen(
                              passedMeal: meal,
                              onDeletePressed: () async {
                                withLightImpact();

                                final success = await mealsController.deleteMeal(
                                  meal: meal,
                                  context: context,
                                );

                                if (success) {
                                  onDeleted();
                                }
                              },
                              onEditPressed: () {
                                withLightImpact();
                                Navigator.of(sheetContext).pop();
                                mealsController.onAddManualMealPressed(
                                  context,
                                  passedMeal: meal,
                                  isCopyingMeal: false,
                                );
                              },
                              onCopyPressed: () {
                                withLightImpact();
                                Navigator.of(sheetContext).pop();
                                mealsController.onAddManualMealPressed(
                                  context,
                                  passedMeal: meal,
                                  isCopyingMeal: true,
                                );
                              },
                            ),
                          );
                        },
                        onDeletePressed: (meal) {
                          withLightImpact();
                          return mealsController.deleteMeal(
                            meal: meal,
                            context: context,
                          );
                        },
                        onEditPressed: (meal) {
                          withLightImpact();
                          mealsController.onAddManualMealPressed(
                            context,
                            passedMeal: meal,
                            isCopyingMeal: false,
                          );
                        },
                        onCopyPressed: (meal) {
                          withLightImpact();
                          mealsController.onAddManualMealPressed(
                            context,
                            passedMeal: meal,
                            isCopyingMeal: true,
                          );
                        },
                      ),
                    );
                  },
                  shortDayString: shortDayString,
                  fullDayString: fullDayString,
                  currentCalories: currentCalories,
                  currentProtein: currentProtein,
                  currentCarbs: currentCarbs,
                  currentFat: currentFat,
                  dailyCalories: userMetrics?.dailyCalories,
                  dailyProtein: userMetrics?.dailyProtein,
                  dailyCarbs: userMetrics?.dailyCarbs,
                  dailyFat: userMetrics?.dailyFat,
                ),
                const SliverToBoxAdapter(
                  child: SizedBox(height: 8),
                ),

                ///
                /// SUCCESS
                ///
                if (meals.isNotEmpty)
                  MealsSuccess(
                    showImages: showImages,
                    meals: meals,
                    onPressed: (meal) {
                      track(
                        AnalyticsEvent.mealDetailsOpened,
                        parameters: {
                          'source': 'history',
                        },
                      );

                      withLightImpact();
                      showBlurredModalBottomSheet(
                        sheet: SheetName.viewMeal,
                        context: context,
                        builder: (context) => ViewMealScreen(
                          passedMeal: meal,
                          onDeletePressed: () {
                            withLightImpact();
                            mealsController.deleteMeal(
                              meal: meal,
                              context: context,
                            );
                          },
                          onEditPressed: () {
                            withLightImpact();
                            mealsController.onAddManualMealPressed(
                              context,
                              passedMeal: meal,
                              isCopyingMeal: false,
                            );
                          },
                          onCopyPressed: () {
                            withLightImpact();
                            mealsController.onAddManualMealPressed(
                              context,
                              passedMeal: meal,
                              isCopyingMeal: true,
                            );
                          },
                        ),
                      );
                    },
                    onDeletePressed: (meal) {
                      withLightImpact();
                      mealsController.deleteMeal(
                        meal: meal,
                        context: context,
                      );
                    },
                    onEditPressed: (meal) {
                      withLightImpact();
                      mealsController.onAddManualMealPressed(
                        context,
                        passedMeal: meal,
                        isCopyingMeal: false,
                      );
                    },
                    onCopyPressed: (meal) {
                      withLightImpact();
                      mealsController.onAddManualMealPressed(
                        context,
                        passedMeal: meal,
                        isCopyingMeal: true,
                      );
                    },
                  ),

                ///
                /// EMPTY
                ///
                if (!isLoading && meals.isEmpty && error == null) MealsEmpty(),

                ///
                /// LOADING
                ///
                if (isLoading) MealsLoading(),

                ///
                /// ERROR
                ///
                if (!isLoading && error != null)
                  MealsError(
                    error: error,
                  ),

                ///
                /// BOTTOM SPACING
                ///
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: getBottomSpacingWithFab(
                      context,
                      fabHeight: isLoading || meals.isEmpty
                          ? 0
                          : (error != null
                                ? fabSize
                                : aiMealsEnabled
                                ? stackedFabHeight
                                : smallFabSize),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
