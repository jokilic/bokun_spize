import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:uuid/uuid.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/durations.dart';
import '../../services/firebase_service.dart';
import '../../services/storage_service.dart';
import '../../services/subscriptions_service.dart';
import '../../theme/extensions.dart';
import '../../util/daily_comparison.dart';
import '../../util/date_time.dart';
import '../../util/dependencies.dart';
import '../../util/spacing.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/navigation_bar_widget.dart';
import '../account/sheets/paywall/paywall_sheet.dart';
import 'weights_controller.dart';
import 'widgets/weights_app_bar.dart';
import 'widgets/weights_empty.dart';
import 'widgets/weights_error.dart';
import 'widgets/weights_graph.dart';
import 'widgets/weights_loading.dart';
import 'widgets/weights_success.dart';

class WeightsScreen extends WatchingStatefulWidget {
  @override
  State<WeightsScreen> createState() => _WeightsScreenState();
}

class _WeightsScreenState extends State<WeightsScreen> {
  late final ScrollController scrollController;

  @override
  void initState() {
    super.initState();

    scrollController = ScrollController();
    scrollController.addListener(onScroll);

    final graphCalendarDays = getIt.get<StorageService>().value.calendarDays.weightsCalendarDays;

    registerIfNotInitialized<WeightsController>(
      () => WeightsController(
        firebase: getIt.get<FirebaseService>(),
        graphCalendarDays: graphCalendarDays,
      ),
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  void dispose() {
    scrollController.removeListener(onScroll);
    scrollController.dispose();
    // unRegisterIfNotDisposed<WeightsController>();
    super.dispose();
  }

  void onScroll() {
    if (!scrollController.hasClients || scrollController.position.extentAfter > 600) {
      return;
    }

    unawaited(
      getIt.get<WeightsController>().loadMoreWeightTracks(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storageService = getIt.get<StorageService>();
    final weightsController = getIt.get<WeightsController>();

    final state = watchIt<WeightsController>().value;

    final error = state.error;
    final isLoading = state.isLoading;
    final isHistoryLoading = state.isHistoryLoading;
    final isLoadingMore = state.isLoadingMore;
    final weightTracks = state.weightTracks;

    final savedGraphCalendarDays = watchIt<StorageService>().value.calendarDays.weightsCalendarDays;
    final subscriptions = watchIt<SubscriptionsService>();

    final isPlus = subscriptions.value.status == SubscriptionStatus.subscribed;
    final graphCalendarDays = isPlus || isFreeGraphCalendarRange(savedGraphCalendarDays) ? savedGraphCalendarDays : maxFreeGraphCalendarDays;

    /// Store last `weightTrack`
    final lastWeightTrack = weightTracks.firstOrNull;

    final comparison = getDailyComparison(
      history: weightTracks.map(
        (entry) => (
          date: entry.dateTime,
          value: entry.weight,
        ),
      ),
      calendarDays: graphCalendarDays,
    );
    final comparisonLabel = comparison == null
        ? null
        : getComparisonLabel(
            comparison: comparison,
            languageCode: context.locale.languageCode,
          );

    return ColoredBox(
      color: context.colors.scaffoldBackground,
      child: Scaffold(
        bottomNavigationBar: NavigationBarWidget(),
        floatingActionButton: isLoading
            ? null
            : error != null
            ? SizedBox(
                height: 68,
                width: 68,
                child: FloatingActionButton(
                  heroTag: const ValueKey('meals-retry-fab'),
                  elevation: 0,
                  backgroundColor: context.colors.carbs,
                  foregroundColor: context.colors.listTileBackground,
                  splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  shape: const CircleBorder(),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    weightsController.retryWeightTracks();
                  },
                  child: PhosphorIcon(
                    PhosphorIconsBold.arrowClockwise,
                    color: context.colors.buttonText,
                    size: 32,
                  ),
                ),
              )
            : SizedBox(
                height: 68,
                width: 68,
                child: FloatingActionButton(
                  heroTag: const ValueKey('weights-fab'),
                  elevation: 0,
                  backgroundColor: context.colors.carbs,
                  foregroundColor: context.colors.listTileBackground,
                  splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  hoverColor: Colors.transparent,
                  focusColor: Colors.transparent,
                  shape: const CircleBorder(),
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    weightsController.onAddWeightPressed(
                      context: context,
                      initialWeight: lastWeightTrack?.weight ?? 75.0,
                      weightTrackId: const Uuid().v1(),
                    );
                  },
                  child: PhosphorIcon(
                    PhosphorIconsBold.plus,
                    color: context.colors.buttonText,
                    size: 32,
                  ),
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
              controller: scrollController,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const BouncingScrollPhysics(),
              slivers: [
                ///
                /// APP BAR
                ///
                WeightsAppBar(
                  isLoading: isLoading,
                  isHistoryLoading: isHistoryLoading,
                  dayString: lastWeightTrack != null
                      ? getDateString(
                          date: lastWeightTrack.dateTime,
                          dateFormat: 'EEEE, dd MMM',
                          languageCode: context.locale.languageCode,
                          includeYearIfNotCurrentYear: true,
                        )
                      : 'weightsErrorNoWeights'.tr(),
                  currentWeight: lastWeightTrack?.weight,
                  weightChange: comparison?.change,
                  comparisonLabel: comparisonLabel,
                ),

                ///
                /// GRAPH
                ///
                if (weightTracks.length >= 2 || isLoading || isHistoryLoading)
                  WeightsGraph(
                    isLoading: isLoading || isHistoryLoading,
                    isPlus: isPlus,
                    onSelectedDays: (newWeightsCalendarDays) {
                      HapticFeedback.lightImpact();

                      /// Checks if [PaywallSheet] should be shown
                      final showPaywall = !isFreeGraphCalendarRange(newWeightsCalendarDays) && subscriptions.value.status != SubscriptionStatus.subscribed;

                      /// Open the paywall for a locked range
                      if (showPaywall) {
                        showBlurredModalBottomSheet<bool>(
                          context: context,
                          builder: (_) => PaywallSheet(),
                        );
                        return;
                      }

                      /// Save the available range
                      weightsController.setGraphCalendarDays(newWeightsCalendarDays);
                      storageService.setWeightsCalendarDays(newWeightsCalendarDays);
                    },
                    dayEntries: weightsController.graphCalendarDayOptions,
                    weightTracks: weightTracks,
                    calendarDays: graphCalendarDays,
                  ),

                ///
                /// SUCCESS
                ///
                if (weightTracks.isNotEmpty)
                  WeightsSuccess(
                    weightTracks: weightTracks,
                    calendarDays: graphCalendarDays,
                    onDeletePressed: (weightTrack) {
                      HapticFeedback.lightImpact();
                      weightsController.deleteWeightTrack(
                        weightTrack: weightTrack,
                        context: context,
                      );
                    },
                  ),

                ///
                /// EMPTY
                ///
                if (!isLoading && weightTracks.isEmpty && error == null) WeightsEmpty(),

                ///
                /// LOADING
                ///
                if (isLoading) const WeightsLoading(),

                ///
                /// LOADING MORE
                ///
                if (isLoadingMore) const WeightsLoading(itemCount: 3),

                ///
                /// ERROR
                ///
                if (!isLoading && error != null)
                  WeightsError(
                    error: error,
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
        ),
      ),
    );
  }
}
