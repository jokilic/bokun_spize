import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart' hide SearchController;
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/constants.dart';
import '../../constants/durations.dart';
import '../../models/meal/meal.dart';
import '../../services/firebase_service.dart';
import '../../services/remote_config_service.dart';
import '../../services/speech_to_text_service.dart';
import '../../theme/extensions.dart';
import '../../util/dependencies.dart';
import '../../util/haptics.dart';
import '../../util/spacing.dart';
import '../../widgets/text_field_widget.dart';
import 'search_controller.dart';
// import 'widgets/search_empty.dart';
import 'widgets/search_error.dart';
import 'widgets/search_loading.dart';
import 'widgets/search_success.dart';

class SearchScreen extends WatchingStatefulWidget {
  final String languageCode;
  final Function({
    required Meal meal,
    required Function() onDeleted,
  })
  onMealPressed;
  final Future<bool> Function(Meal meal) onDeletePressed;
  final Function(Meal meal) onEditPressed;
  final Function(Meal meal) onCopyPressed;

  const SearchScreen({
    required this.languageCode,
    required this.onMealPressed,
    required this.onDeletePressed,
    required this.onEditPressed,
    required this.onCopyPressed,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  @override
  void initState() {
    super.initState();

    registerIfNotInitialized<SearchController>(
      () => SearchController(
        firebase: getIt.get<FirebaseService>(),
        remoteConfig: getIt.get<RemoteConfigService>(),
        speechToText: getIt.get<SpeechToTextService>(),
        languageCode: widget.languageCode,
      ),
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  void dispose() {
    unRegisterIfNotDisposed<SearchController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchController = getIt.get<SearchController>();

    final (:error, :isLoading, :meals) = watchPropertyValue(
      (controller) {
        final state = controller.value;

        return (
          error: state.error,
          isLoading: state.isLoading,
          meals: state.meals,
        );
      },
      target: searchController,
    );
    final (:available, :isListening) = watchPropertyValue(
      (service) => service.microphoneState,
      target: searchController.speechToText,
    );
    final showImages = watchPropertyValue<RemoteConfigService, bool>(
      (service) => service.value.showImageMealListTile,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: AnimatedSize(
          duration: BokunSpizeDurations.animation,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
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
                            'searchTitle'.tr(),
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
                      'searchSubtitle'.tr(),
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
              /// TEXT FIELD & SPEECH TO TEXT
              ///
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
                          autofocus: true,
                          controller: searchController.textEditingController,
                          focusNode: searchController.focusNode,
                          onChanged: (_) => searchController.stopSpeechToTextIfListening(),
                          onSubmitted: (_) => searchController.searchMeals(),
                          textInputAction: TextInputAction.search,
                          title: 'searchTextFieldTitle'.tr(),
                          hintText: 'searchTextFieldHint'.tr(),
                          textColor: context.colors.text,
                        ),

                        ///
                        /// SPEECH TO TEXT ICON
                        ///
                        Positioned(
                          bottom: 8,
                          right: 8,
                          child: TapRegion(
                            onTapOutside: (_) => searchController.stopSpeechToTextIfListening(),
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
                                  searchController.onSpeechToTextPressed(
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
              const SliverToBoxAdapter(
                child: SizedBox(height: 8),
              ),

              ///
              /// SEARCH RESULTS
              ///
              if (meals.isNotEmpty)
                SearchSuccess(
                  showImages: showImages,
                  meals: meals,
                  onPressed: (meal) => widget.onMealPressed(
                    meal: meal,
                    onDeleted: () => searchController.removeMeal(meal),
                  ),
                  onDeletePressed: widget.onDeletePressed,
                  onDeleted: searchController.removeMeal,
                  onEditPressed: widget.onEditPressed,
                  onCopyPressed: widget.onCopyPressed,
                )
              else if (isLoading)
                SearchLoading()
              else if (error != null)
                SearchError(
                  error: error,
                ),
              // else if (state.query.isNotEmpty)
              //   SearchEmpty(
              //     query: state.query,
              //   ),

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
      ),
    );
  }
}
