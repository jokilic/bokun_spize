import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/constants.dart';
import '../../constants/durations.dart';
import '../../models/meal/meal.dart';
import '../../models/meal/nutrition.dart';
import '../../services/analytics_service.dart';
import '../../services/speech_to_text_service.dart';
import '../../theme/extensions.dart';
import '../../util/date_time.dart';
import '../../util/dependencies.dart';
import '../../util/meal.dart';
import '../../util/parse.dart';
import '../../util/spacing.dart';
import '../../util/typedefs.dart';
import '../../widgets/meal_image.dart';
import '../../widgets/text_field_widget.dart';
import 'manual_add_meal_controller.dart';
import 'widgets/manual_add_meal_food_list_tile.dart';

class ManualAddMealScreen extends WatchingStatefulWidget {
  final String mealId;
  final Meal? passedMeal;
  final bool isCopyingMeal;
  final Function()? onDeletePressed;
  final bool shouldShowExplanation;

  const ManualAddMealScreen({
    required this.mealId,
    required this.passedMeal,
    required this.isCopyingMeal,
    required this.onDeletePressed,
    required this.shouldShowExplanation,
  });

  @override
  State<ManualAddMealScreen> createState() => _ManualAddMealScreenState();
}

class _ManualAddMealScreenState extends State<ManualAddMealScreen> {
  final randomMeal = getRandomManualMealExample();

  @override
  void initState() {
    super.initState();

    registerIfNotInitialized<ManualAddMealController>(
      () => ManualAddMealController(
        speechToText: getIt.get<SpeechToTextService>(),
        analytics: getIt.get<AnalyticsService>(),
        passedMeal: widget.passedMeal,
        isCopyingMeal: widget.isCopyingMeal,
      ),
      instanceName: widget.mealId,
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  void dispose() {
    unRegisterIfNotDisposed<ManualAddMealController>(
      instanceName: widget.mealId,
    );
    super.dispose();
  }

  void handleOnPressed({
    required Function() onPressed,
  }) {
    /// Hide snackbars & keyboard
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    FocusManager.instance.primaryFocus?.unfocus();

    HapticFeedback.lightImpact();

    onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final mealController = getIt.get<ManualAddMealController>(
      instanceName: widget.mealId,
    );

    /// Reference to `state`
    final state = watchIt<ManualAddMealController>(
      instanceName: widget.mealId,
    ).value;
    final speechToTextState = watchIt<SpeechToTextService>().value;

    final available = speechToTextState.available;
    final isListening = speechToTextState.isListening;

    final imageFile = state.imageFile;
    final imageStoragePath = state.imageStoragePath;
    final foods = state.foods;
    final mealDate = state.mealDate;
    final mealTime = state.mealTime;
    final validation = state.validation;

    final date = getDateString(
      date: mealDate,
      dateFormat: 'dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    final time = getDateString(
      date: mealTime,
      dateFormat: 'HH:mm',
      useTodayYesterdayTomorrow: false,
      languageCode: context.locale.languageCode,
    );

    final isCopyingMeal = widget.isCopyingMeal;
    final isEditingMeal = widget.passedMeal != null && !isCopyingMeal;

    final showText = !isCopyingMeal || mealController.nameTextEditingController.text.trim().isNotEmpty;
    final showImage = !isCopyingMeal || imageStoragePath != null || imageFile != null;

    /// Keep the entrance sequence in layout order when optional sections are hidden
    final firstContentAnimationStep = widget.shouldShowExplanation ? 4 : 3;
    final imageAnimationStep = firstContentAnimationStep + (showText ? 1 : 0);
    final nutritionAnimationStep = imageAnimationStep + (showImage ? 1 : 0);
    final foodListAnimationStep = nutritionAnimationStep + 4;

    /// Count the complete food list as one animation step when it is visible
    final addFoodAnimationStep = foodListAnimationStep + ((foods?.isNotEmpty ?? false) ? 1 : 0);
    final dateTimeAnimationStep = isCopyingMeal ? nutritionAnimationStep : addFoodAnimationStep + 1;

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(
              child: SizedBox(height: 24),
            ),

            ///
            /// TITLE & CLOSE BUTTON
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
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
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ///
                      /// DELETE BUTTON
                      ///
                      Opacity(
                        opacity: isEditingMeal ? 1 : 0,
                        child: IgnorePointer(
                          ignoring: !isEditingMeal,
                          child: IconButton(
                            onPressed: () {
                              if (widget.onDeletePressed != null) {
                                handleOnPressed(
                                  onPressed: () => widget.onDeletePressed!(),
                                );
                                Navigator.of(context).pop();
                              }
                            },
                            icon: const PhosphorIcon(
                              PhosphorIconsBold.trash,
                              size: 22,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.all(10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(100),
                              ),
                              backgroundColor: context.colors.delete,
                              foregroundColor: context.colors.buttonText,
                            ),
                          ),
                        ),
                      ),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          isCopyingMeal ? 'manualAddMealCopyTitle'.tr() : (isEditingMeal ? 'manualAddMealEditTitle'.tr() : 'logMeal'.tr()),
                          style: context.textStyles.screenTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ///
                      /// CLOSE BUTTON
                      ///
                      IconButton(
                        onPressed: Navigator.of(context).pop,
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
                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                          foregroundColor: context.colors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            ///
            /// SUBTITLE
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
                      begin: Offset(0, 8),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Text(
                    isEditingMeal ? 'manualAddMealEditSubtitle'.tr() : 'manualAddMealSubtitle'.tr(),
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
            ),

            ///
            /// EXPLANATION
            ///
            if (widget.shouldShowExplanation) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * 3,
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
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(listTileRadius),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(listTileRadius),
                        highlightColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                        splashColor: Colors.transparent,
                        hoverColor: Colors.transparent,
                        focusColor: Colors.transparent,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(listTileRadius),
                            color: context.colors.listTileBackground.withValues(alpha: 0.5),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ///
                              /// ICON
                              ///
                              ClipRRect(
                                borderRadius: BorderRadius.circular(100),
                                child: PhosphorIcon(
                                  PhosphorIconsBold.info,
                                  color: context.colors.protein,
                                  size: listTileIconRadius / 2.5,
                                ),
                              ),
                              const SizedBox(width: 12),

                              ///
                              /// TEXT
                              ///
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'manualAddMealExplanationTitle'.tr(),
                                      style: context.textStyles.infoCardTitle.copyWith(
                                        color: context.colors.protein,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'manualAddMealExplanationText1'.tr(),
                                      style: context.textStyles.infoCardDescription,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'manualAddMealExplanationText2'.tr(),
                                      style: context.textStyles.infoCardDescription,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 8),
              ),
            ],

            ///
            /// TEXT FIELD & SPEECH TO TEXT
            ///
            if (showText) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * firstContentAnimationStep,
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
                    child: Stack(
                      children: [
                        ///
                        /// TEXT FIELD
                        ///
                        TextFieldWidget(
                          readOnly: isCopyingMeal,
                          controller: mealController.nameTextEditingController,
                          focusNode: mealController.nameFocusNode,
                          onChanged: (_) => mealController.stopSpeechToTextIfListening(),
                          onSubmitted: (_) => mealController.caloriesFocusNode.requestFocus(),
                          title: 'manualAddMealTextFieldTitle'.tr(),
                          hintText: isCopyingMeal ? 'manualAddMealTextFieldCopyHint'.tr() : '${'forExample'.tr()} $randomMeal',
                          textColor: context.colors.text,
                        ),

                        ///
                        /// SPEECH TO TEXT ICON
                        ///
                        if (!isCopyingMeal)
                          Positioned(
                            bottom: 8,
                            right: 8,
                            child: TapRegion(
                              onTapOutside: (_) => mealController.stopSpeechToTextIfListening(),
                              child: Animate(
                                onPlay: (controller) {
                                  if (isListening) {
                                    controller.loop(
                                      reverse: true,
                                      min: 0.6,
                                    );
                                  }
                                },
                                effects: [
                                  if (isListening)
                                    const FadeEffect(
                                      duration: BokunSpizeDurations.speechToTextShimmer,
                                      curve: Curves.easeIn,
                                    ),
                                ],
                                child: IconButton(
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    mealController.onSpeechToTextPressed(
                                      languageCode: context.locale.languageCode,
                                      speechToTextAvailable: available,
                                    );
                                  },
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.microphone,
                                    size: 22,
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    elevation: 0,
                                    padding: const EdgeInsets.all(10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    backgroundColor: isListening ? context.colors.delete : context.colors.listTileBackground.withValues(alpha: 0.5),
                                    foregroundColor: isListening ? context.colors.listTileBackground : context.colors.delete,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (showImage)
                const SliverToBoxAdapter(
                  child: SizedBox(height: 8),
                ),
            ],

            ///
            /// NETWORK IMAGE
            ///
            if (imageStoragePath != null && imageFile == null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    key: ValueKey('meal-image-$imageStoragePath'),
                    delay: BokunSpizeDurations.stateTransitionStagger * imageAnimationStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 14),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(listTileRadius),
                          child: SizedBox(
                            height: 160,
                            width: double.infinity,
                            child: MealImage(
                              imageStoragePath: imageStoragePath,
                              imageBlurHash: widget.passedMeal?.imageStoragePath == imageStoragePath ? widget.passedMeal?.imageBlurHash : null,
                              height: 160,
                              width: double.infinity,
                              errorWidget: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(listTileRadius),
                                ),
                                height: 160,
                                width: double.infinity,
                                child: PhosphorIcon(
                                  PhosphorIconsBold.warningOctagon,
                                  size: 56,
                                  color: context.colors.delete,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (!isCopyingMeal)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: IconButton(
                              onPressed: () => handleOnPressed(
                                onPressed: mealController.removeImage,
                              ),
                              icon: const PhosphorIcon(
                                PhosphorIconsBold.trash,
                                size: 20,
                              ),
                              style: IconButton.styleFrom(
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                elevation: 0,
                                padding: const EdgeInsets.all(10),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(100),
                                ),
                                backgroundColor: context.colors.listTileBackground,
                                foregroundColor: context.colors.delete,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              )
            ///
            /// LOCAL IMAGE
            ///
            else if (imageFile != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    key: ValueKey('meal-image-$imageFile'),
                    delay: BokunSpizeDurations.stateTransitionStagger * imageAnimationStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 14),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Stack(
                      children: [
                        ///
                        /// IMAGE
                        ///
                        ClipRRect(
                          borderRadius: BorderRadius.circular(listTileRadius),
                          child: Image.file(
                            imageFile,
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(listTileRadius),
                              ),
                              height: 160,
                              width: double.infinity,
                              child: PhosphorIcon(
                                PhosphorIconsBold.warningOctagon,
                                size: 56,
                                color: context.colors.delete,
                              ),
                            ),
                          ),
                        ),

                        ///
                        /// DELETE
                        ///
                        Positioned(
                          right: 8,
                          top: 8,
                          child: IconButton(
                            onPressed: () => handleOnPressed(
                              onPressed: mealController.removeImage,
                            ),
                            icon: const PhosphorIcon(
                              PhosphorIconsBold.trash,
                              size: 20,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              elevation: 0,
                              padding: const EdgeInsets.all(10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(100),
                              ),
                              backgroundColor: context.colors.listTileBackground,
                              foregroundColor: context.colors.delete,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            ///
            /// EMPTY IMAGE
            ///
            else if (!isCopyingMeal)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    key: ValueKey(
                      'meal-image-empty-${widget.isCopyingMeal}',
                    ),
                    delay: BokunSpizeDurations.stateTransitionStagger * imageAnimationStep,
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 14),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.animation,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(listTileRadius),
                        color: context.colors.listTileBackground.withValues(
                          alpha: isCopyingMeal ? 0.25 : 0.5,
                        ),
                      ),
                      height: 160,
                      width: double.infinity,
                      child: isCopyingMeal
                          ? Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () {},
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.cameraSlash,
                                    size: 32,
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    elevation: 0,
                                    padding: const EdgeInsets.all(16),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.25),
                                    foregroundColor: context.colors.text,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'manualAddMealNoImage'.tr(),
                                  style: context.textStyles.emptyStateDescription.copyWith(
                                    color: context.colors.text,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            )
                          : Row(
                              spacing: 56,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ///
                                /// CAMERA
                                ///
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      IconButton(
                                        onPressed: () => handleOnPressed(
                                          onPressed: mealController.onCameraPressed,
                                        ),
                                        icon: const PhosphorIcon(
                                          PhosphorIconsBold.cameraPlus,
                                          size: 32,
                                        ),
                                        style: IconButton.styleFrom(
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          elevation: 0,
                                          padding: const EdgeInsets.all(16),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(100),
                                          ),
                                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                                          foregroundColor: context.colors.protein,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'camera'.tr(),
                                        style: context.textStyles.imageSourceAction,
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),

                                ///
                                /// GALLERY
                                ///
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      IconButton(
                                        onPressed: () => handleOnPressed(
                                          onPressed: mealController.onGalleryPressed,
                                        ),
                                        icon: const PhosphorIcon(
                                          PhosphorIconsBold.images,
                                          size: 32,
                                        ),
                                        style: IconButton.styleFrom(
                                          minimumSize: Size.zero,
                                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                          elevation: 0,
                                          padding: const EdgeInsets.all(16),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(100),
                                          ),
                                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                                          foregroundColor: context.colors.protein,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'gallery'.tr(),
                                        style: context.textStyles.imageSourceAction,
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 16),
            ),

            if (!isCopyingMeal) ...[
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
                    delay: BokunSpizeDurations.stateTransitionStagger * nutritionAnimationStep,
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
              /// CALORIES
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * (nutritionAnimationStep + 1),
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
                    child: TextFieldWidget(
                      readOnly: isCopyingMeal,
                      controller: mealController.caloriesTextEditingController,
                      focusNode: mealController.caloriesFocusNode,
                      onChanged: (_) => mealController.stopSpeechToTextIfListening(),
                      onSubmitted: (_) => mealController.proteinFocusNode.requestFocus(),
                      title: 'calories'.tr(),
                      hintText: 'zeroHint'.tr(),
                      rightText: 'caloriesUnit'.tr(),
                      textColor: context.colors.protein,
                      keyboardType: TextInputType.number,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 8),
              ),

              ///
              /// NUTRITION
              ///
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * (nutritionAnimationStep + 2),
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
                    child: Row(
                      spacing: 20,
                      children: [
                        ///
                        /// PROTEIN
                        ///
                        Expanded(
                          child: TextFieldWidget(
                            readOnly: isCopyingMeal,
                            controller: mealController.proteinTextEditingController,
                            focusNode: mealController.proteinFocusNode,
                            onChanged: (_) => mealController.stopSpeechToTextIfListening(),
                            onSubmitted: (_) => mealController.carbsFocusNode.requestFocus(),
                            title: 'protein'.tr(),
                            hintText: 'zeroHint'.tr(),
                            rightText: 'gramUnit'.tr(),
                            textColor: context.colors.protein,
                            keyboardType: TextInputType.number,
                          ),
                        ),

                        ///
                        /// CARBS
                        ///
                        Expanded(
                          child: TextFieldWidget(
                            readOnly: isCopyingMeal,
                            controller: mealController.carbsTextEditingController,
                            focusNode: mealController.carbsFocusNode,
                            onChanged: (_) => mealController.stopSpeechToTextIfListening(),
                            onSubmitted: (_) => mealController.fatsFocusNode.requestFocus(),
                            title: 'carbs'.tr(),
                            hintText: 'zeroHint'.tr(),
                            rightText: 'gramUnit'.tr(),
                            textColor: context.colors.carbs,
                            keyboardType: TextInputType.number,
                          ),
                        ),

                        ///
                        /// FAT
                        ///
                        Expanded(
                          child: TextFieldWidget(
                            readOnly: isCopyingMeal,
                            controller: mealController.fatsTextEditingController,
                            focusNode: mealController.fatsFocusNode,
                            title: 'fats'.tr(),
                            hintText: 'zeroHint'.tr(),
                            rightText: 'gramUnit'.tr(),
                            textColor: context.colors.fat,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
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
                    delay: BokunSpizeDurations.stateTransitionStagger * (foodListAnimationStep - 1),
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
              if (foods?.isNotEmpty ?? false) ...[
                SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * foodListAnimationStep,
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
                    child: Column(
                      children: [
                        for (var index = 0; index < foods!.length; index++)
                          KeyedSubtree(
                            key: ObjectKey(foods[index]),
                            child: ManualAddMealFoodListTile(
                              enabled: !isCopyingMeal,
                              onPressed: isCopyingMeal
                                  ? () {}
                                  : () => handleOnPressed(
                                      onPressed: () => mealController.onAddFoodPressed(
                                        context,
                                        passedFood: foods[index],
                                      ),
                                    ),
                              onDeletePressed: () {
                                HapticFeedback.lightImpact();
                                mealController.deleteFood(
                                  index: index,
                                );
                              },
                              food: foods[index],
                              index: index,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (!isCopyingMeal)
                  const SliverToBoxAdapter(
                    child: SizedBox(height: 8),
                  ),
              ],

              ///
              /// ADD FOOD BUTTON
              ///
              if (!isCopyingMeal)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: marginHorizontal,
                    vertical: 8,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Animate(
                      delay: BokunSpizeDurations.stateTransitionStagger * addFoodAnimationStep,
                      effects: const [
                        FadeEffect(
                          duration: BokunSpizeDurations.animation,
                          curve: Curves.easeOut,
                        ),
                        MoveEffect(
                          begin: Offset(0, 14),
                          end: Offset.zero,
                          duration: BokunSpizeDurations.animation,
                          curve: Curves.easeOutCubic,
                        ),
                      ],
                      child: ElevatedButton.icon(
                        onPressed: (foods?.length ?? 0) >= Meal.maximumFoods
                            ? null
                            : () => handleOnPressed(
                                onPressed: () => mealController.onAddFoodPressed(
                                  context,
                                  passedFood: null,
                                ),
                              ),
                        icon: PhosphorIcon(
                          PhosphorIconsBold.plus,
                          color: context.colors.text,
                          size: 20,
                        ),
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          shape: const StadiumBorder(),
                          textStyle: context.textStyles.secondaryButton,
                          padding: const EdgeInsets.all(16),
                          shadowColor: Colors.transparent,
                          overlayColor: Colors.transparent,
                          surfaceTintColor: context.colors.text.withValues(alpha: 0.5),
                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                          foregroundColor: context.colors.text,
                          disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.25),
                          disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
                        ),
                        label: Text(
                          'manualAddMealAddFoodButton'.tr(),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 16),
              ),
            ],

            ///
            /// DATE & TIME TITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * dateTimeAnimationStep,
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
                    'dateTime'.tr(),
                    style: context.textStyles.sectionTitle,
                  ),
                ),
              ),
            ),

            ///
            /// DATE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (dateTimeAnimationStep + 1),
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
                  child: Material(
                    color: context.colors.listTileBackground.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(listTileRadius),
                    child: InkWell(
                      onTap: () => handleOnPressed(
                        onPressed: () => mealController.updateDateViaPicker(context),
                      ),
                      borderRadius: BorderRadius.circular(listTileRadius),
                      highlightColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                      splashColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(listTileRadius),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ///
                                  /// TITLE
                                  ///
                                  Text(
                                    'date'.tr().toUpperCase(),
                                    style: context.textStyles.compactFieldLabel,
                                  ),
                                  const SizedBox(height: 6),

                                  ///
                                  /// DATE
                                  ///
                                  Text(
                                    date,
                                    style: context.textStyles.sectionTitle,
                                  ),
                                ],
                              ),
                            ),

                            ///
                            /// ICON
                            ///
                            PhosphorIcon(
                              PhosphorIconsBold.calendarPlus,
                              size: 28,
                              color: context.colors.protein,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 8),
            ),

            ///
            /// TIME
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (dateTimeAnimationStep + 2),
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
                  child: Material(
                    color: context.colors.listTileBackground.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(listTileRadius),
                    child: InkWell(
                      onTap: () => handleOnPressed(
                        onPressed: () => mealController.updateTimeViaPicker(context),
                      ),
                      borderRadius: BorderRadius.circular(listTileRadius),
                      highlightColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                      splashColor: Colors.transparent,
                      hoverColor: Colors.transparent,
                      focusColor: Colors.transparent,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 16,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(listTileRadius),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ///
                                  /// TITLE
                                  ///
                                  Text(
                                    'time'.tr().toUpperCase(),
                                    style: context.textStyles.compactFieldLabel,
                                  ),
                                  const SizedBox(height: 6),

                                  ///
                                  /// TIME
                                  ///
                                  Text(
                                    time,
                                    style: context.textStyles.sectionTitle,
                                  ),
                                ],
                              ),
                            ),

                            ///
                            /// ICON
                            ///
                            PhosphorIcon(
                              PhosphorIconsBold.clock,
                              size: 28,
                              color: context.colors.protein,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            ///
            /// SAVE BUTTON
            ///
            const SliverToBoxAdapter(
              child: SizedBox(height: 32),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * (dateTimeAnimationStep + 3),
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 14),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: validation
                          ? () => handleOnPressed(
                              onPressed: () {
                                /// Dismiss sheet with the complete manual meal result
                                Navigator.of(context).pop<ManualMealResult>(
                                  (
                                    name: mealController.nameTextEditingController.text.trim(),
                                    dateTime: getMealDateTime(
                                      mealDate: mealDate,
                                      mealTime: mealTime,
                                    ),
                                    nutrition: Nutrition(
                                      calories: parseNumberForFood(
                                        mealController.caloriesTextEditingController.text.trim(),
                                        originalValue: widget.passedMeal?.nutrition?.calories,
                                      ),
                                      protein: parseNumberForFood(
                                        mealController.proteinTextEditingController.text.trim(),
                                        originalValue: widget.passedMeal?.nutrition?.protein,
                                      ),
                                      carbs: parseNumberForFood(
                                        mealController.carbsTextEditingController.text.trim(),
                                        originalValue: widget.passedMeal?.nutrition?.carbs,
                                      ),
                                      fat: parseNumberForFood(
                                        mealController.fatsTextEditingController.text.trim(),
                                        originalValue: widget.passedMeal?.nutrition?.fat,
                                      ),
                                    ),
                                    foods: List.from(
                                      foods ?? [],
                                    ),
                                    imageFile: imageFile,
                                    imageStoragePath: imageStoragePath,
                                  ),
                                );
                              },
                            )
                          : null,
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        shape: const StadiumBorder(),
                        textStyle: context.textStyles.mainButton,
                        padding: const EdgeInsets.all(20),
                        backgroundColor: context.colors.protein,
                        foregroundColor: context.colors.buttonText,
                        disabledBackgroundColor: context.colors.protein.withValues(alpha: 0.25),
                        disabledForegroundColor: context.colors.buttonText.withValues(alpha: 0.75),
                      ),
                      child: Text(
                        isEditingMeal ? 'editMeal'.tr() : 'logMeal'.tr(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              ),
            ),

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
}
