import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/constants.dart';
import '../../constants/durations.dart';
import '../../services/remote_config_service.dart';
import '../../services/speech_to_text_service.dart';
import '../../services/subscriptions_service.dart';
import '../../theme/extensions.dart';
import '../../util/date_time.dart';
import '../../util/dependencies.dart';
import '../../util/haptics.dart';
import '../../util/meal.dart';
import '../../util/spacing.dart';
import '../../util/tracking.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/text_field_widget.dart';
import '../account/sheets/paywall/paywall_controller.dart';
import '../account/sheets/paywall/paywall_sheet.dart';
import 'ai_add_meal_controller.dart';

class AIAddMealScreen extends WatchingStatefulWidget {
  final String mealId;
  final bool shouldShowExplanation;

  const AIAddMealScreen({
    required this.mealId,
    required this.shouldShowExplanation,
  });

  @override
  State<AIAddMealScreen> createState() => _AIAddMealScreenState();
}

class _AIAddMealScreenState extends State<AIAddMealScreen> {
  final subscriptions = getIt.get<SubscriptionsService>();

  var limitVisible = false;

  /// Record the weekly limit once when the locked action becomes visible
  void trackAccess() {
    final locked = subscriptions.aiMealAccess == false;
    if (locked && !limitVisible) {
      track(
        AnalyticsEvent.aiWeeklyLimitReached,
      );
    }
    limitVisible = locked;
  }

  final randomMeal = getRandomAIMealExample();

  @override
  void initState() {
    super.initState();

    subscriptions.addListener(trackAccess);
    trackAccess();

    registerIfNotInitialized<AIAddMealController>(
      () => AIAddMealController(
        speechToText: getIt.get<SpeechToTextService>(),
        remoteConfig: getIt.get<RemoteConfigService>(),
      ),
      instanceName: widget.mealId,
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  void dispose() {
    subscriptions.removeListener(trackAccess);
    unRegisterIfNotDisposed<AIAddMealController>(
      instanceName: widget.mealId,
    );

    super.dispose();
  }

  /// Dismisses the keyboard and provides haptic feedback before a form action
  void handleOnPressed({
    required Function() onPressed,
  }) {
    /// Hide snackbars & keyboard
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    FocusManager.instance.primaryFocus?.unfocus();

    withLightImpact();

    onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final mealController = getIt.get<AIAddMealController>(
      instanceName: widget.mealId,
    );

    final (:imageFile, :mealDate, :mealTime, :validation) = watchPropertyValue(
      (controller) {
        final state = controller.value;

        return (
          imageFile: state.imageFile,
          mealDate: state.mealDate,
          mealTime: state.mealTime,
          validation: state.validation,
        );
      },
      target: mealController,
    );
    final (:available, :isListening) = watchPropertyValue(
      (service) => service.microphoneState,
      target: mealController.speechToText,
    );
    final aiMealAccess = watchPropertyValue<SubscriptionsService, bool?>(
      (service) => service.aiMealAccess,
      target: subscriptions,
    );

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

    final textFieldAnimationStep = widget.shouldShowExplanation ? 4 : 3;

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
                      /// PLACEHOLDER BUTTON
                      ///
                      Opacity(
                        opacity: 0,
                        child: IgnorePointer(
                          child: IconButton(
                            onPressed: null,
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
                        ),
                      ),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'logMeal'.tr(),
                          style: context.textStyles.screenTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ///
                      /// CLOSE BUTTON
                      ///
                      IconButton(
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
                    'aiAddMealSubtitle'.tr(),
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
                                      'aiAddMealExplanationTitle'.tr(),
                                      style: context.textStyles.infoCardTitle.copyWith(
                                        color: context.colors.protein,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'aiAddMealExplanationText1'.tr(),
                                      style: context.textStyles.infoCardDescription,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'aiAddMealExplanationText2'.tr(),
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
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * textFieldAnimationStep,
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
                        minLines: 3,
                        maxLines: 3,
                        controller: mealController.textEditingController,
                        focusNode: mealController.textFocusNode,
                        onChanged: (_) => mealController.stopSpeechToTextIfListening(),
                        keyboardType: TextInputType.multiline,
                        textInputAction: TextInputAction.newline,
                        title: 'aiAddMealTextFieldTitle'.tr(),
                        hintText: '${'forExample'.tr()} $randomMeal',
                        textColor: context.colors.text,
                      ),

                      ///
                      /// SPEECH TO TEXT ICON
                      ///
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
                                withLightImpact();
                                mealController.onSpeechToTextPressed(
                                  locale: context.locale.languageCode,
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
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
            ),

            ///
            /// LOCAL IMAGE
            ///
            if (imageFile != null)
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    key: ValueKey('meal-image-$imageFile'),
                    delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 1),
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
                              onPressed: () {
                                track(
                                  AnalyticsEvent.mealPhotoRemoved,
                                  parameters: {
                                    'method': 'ai',
                                  },
                                );
                                mealController
                                  ..updateState(imageFile: null)
                                  ..triggerValidation();
                              },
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
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    key: const ValueKey('meal-image-empty'),
                    delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 1),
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
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                      ),
                      height: 160,
                      width: double.infinity,
                      child: Row(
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
                  delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 2),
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
                  delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 3),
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
                  delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 4),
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
                  delay: BokunSpizeDurations.stateTransitionStagger * (textFieldAnimationStep + 5),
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
                      onPressed: switch (aiMealAccess) {
                        /// User doesn't have access to AI meals, open `PaywallSheet`
                        false => () => handleOnPressed(
                          onPressed: () {
                            if (subscriptions.aiMealAccess != false || ModalRoute.of(context)?.isCurrent != true) {
                              return;
                            }

                            track(
                              AnalyticsEvent.aiAccessDenied,
                              parameters: {
                                'source': 'aiMeal',
                              },
                            );
                            showBlurredModalBottomSheet<bool>(
                              sheet: SheetName.paywall,
                              context: context,
                              builder: (_) => const PaywallSheet(source: PaywallSource.aiMeal),
                            );
                          },
                        ),

                        /// User has access to AI meals & validation has passed, finish adding `meal`
                        true when validation => () => handleOnPressed(
                          onPressed: () {
                            if (!mealController.value.validation || subscriptions.aiMealAccess != true) {
                              return;
                            }

                            final words = mealController.textEditingController.text.trim();

                            Navigator.of(context).pop(
                              (
                                words: words.isEmpty ? null : words,
                                dateTime: getMealDateTime(
                                  mealDate: mealDate,
                                  mealTime: mealTime,
                                ),
                                imageFile: imageFile,
                              ),
                            );
                          },
                        ),

                        _ => null,
                      },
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
                        aiMealAccess == false
                            ? 'activateApp'.tr(
                                args: ['appName'.tr()],
                              )
                            : 'logMeal'.tr(),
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
