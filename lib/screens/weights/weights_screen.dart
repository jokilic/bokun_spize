import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:uuid/uuid.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/durations.dart';
import '../../services/firebase_service.dart';
import '../../services/remote_config_service.dart';
import '../../services/storage_service.dart';
import '../../services/subscriptions_service.dart';
import '../../theme/extensions.dart';
import '../../util/calendar_range.dart';
import '../../util/daily_comparison.dart';
import '../../util/date_time.dart';
import '../../util/dependencies.dart';
import '../../util/haptics.dart';
import '../../util/spacing.dart';
import '../../util/tracking.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/navigation_bar_widget.dart';
import '../account/sheets/paywall/paywall_controller.dart';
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
  @override
  void initState() {
    super.initState();

    /// Loads measurements for the currently available range
    final calendarDays = effectiveCalendarDays(
      freeLimit: getIt.get<RemoteConfigService>().value.maxFreeCalendarDays,
      savedDays: getIt.get<StorageService>().value.calendarDays.weightsCalendarDays,
      isPlus: getIt.get<SubscriptionsService>().value.status == SubscriptionStatus.subscribed,
    );

    registerIfNotInitialized<WeightsController>(
      () => WeightsController(
        firebase: getIt.get<FirebaseService>(),
        calendarDays: calendarDays,
      ),
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final storageService = getIt.get<StorageService>();
    final subscriptions = getIt.get<SubscriptionsService>();
    final weightsController = getIt.get<WeightsController>();

    final state = watchIt<WeightsController>().value;

    final error = state.error;
    final isLoading = state.isLoading;
    final isHistoryLoading = state.isHistoryLoading;
    final weightTracks = state.weightTracks;

    /// Skip the graph step when there is too little history to display it
    final historyStep = isLoading || isHistoryLoading || weightTracks.length >= 2 ? 2 : 1;

    final maxFreeCalendarDays = watchPropertyValue<RemoteConfigService, int>(
      (service) => service.value.maxFreeCalendarDays,
    );
    final savedCalendarDays = watchPropertyValue<StorageService, int>(
      (service) => service.value.calendarDays.weightsCalendarDays,
    );
    final isPlus = watchPropertyValue<SubscriptionsService, bool>(
      (service) => service.value.status == SubscriptionStatus.subscribed,
      target: subscriptions,
    );
    final calendarDays = effectiveCalendarDays(
      freeLimit: maxFreeCalendarDays,
      savedDays: savedCalendarDays,
      isPlus: isPlus,
    );

    if (weightsController.calendarDays != calendarDays) {
      WidgetsBinding.instance.addPostFrameCallback(
        (timeStamp) {
          if (mounted) {
            weightsController.setCalendarDays(
              calendarDays,
            );
          }
        },
      );
    }

    /// Store last `weightTrack`
    final lastWeightTrack = weightTracks.firstOrNull;

    final comparison = getDailyComparison(
      history: weightTracks.map(
        (entry) => (
          date: entry.dateTime,
          value: entry.weight,
        ),
      ),
      calendarDays: calendarDays,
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
                    backgroundColor: context.colors.carbs,
                    foregroundColor: context.colors.listTileBackground,
                    splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    shape: const CircleBorder(),
                    onPressed: () {
                      withLightImpact();
                      weightsController.retryWeightTracks();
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
                child: SizedBox(
                  height: fabSize,
                  width: fabSize,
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
                      withLightImpact();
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
                WeightsGraph(
                  isLoading: isLoading || isHistoryLoading,
                  isPlus: isPlus,
                  onSelectedDays: (newWeightsCalendarDays) {
                    withLightImpact();

                    /// Checks if [PaywallSheet] should be shown
                    final showPaywall =
                        !isFreeCalendarRange(
                          days: newWeightsCalendarDays,
                          freeLimit: maxFreeCalendarDays,
                        ) &&
                        subscriptions.value.status != SubscriptionStatus.subscribed;

                    /// Open the paywall for a locked range
                    if (showPaywall) {
                      showBlurredModalBottomSheet<bool>(
                        sheet: SheetName.paywall,
                        context: context,
                        builder: (_) => const PaywallSheet(source: PaywallSource.weights),
                      );
                      return;
                    }

                    if (calendarDays != newWeightsCalendarDays) {
                      track(
                        AnalyticsEvent.weightsRangeChanged,
                        parameters: {
                          'range': newWeightsCalendarDays.toString(),
                        },
                      );
                    }

                    /// Save the available range
                    weightsController.setCalendarDays(newWeightsCalendarDays);
                    storageService.setWeightsCalendarDays(newWeightsCalendarDays);
                  },
                  dayEntries: weightsController.calendarDayOptions,
                  weightTracks: weightTracks,
                  calendarDays: calendarDays,
                  maxFreeCalendarDays: maxFreeCalendarDays,
                ),

                ///
                /// SUCCESS
                ///
                if (weightTracks.isNotEmpty)
                  WeightsSuccess(
                    historyStep: historyStep,
                    weightTracks: weightTracks,
                    visibleCount: countEntriesInRange(
                      entries: weightTracks,
                      dateOf: (entry) => entry.dateTime,
                      calendarDays: calendarDays,
                    ),
                    onDeletePressed: (weightTrack) {
                      withLightImpact();
                      weightsController.deleteWeightTrack(
                        weightTrack: weightTrack,
                        context: context,
                      );
                    },
                  ),

                ///
                /// EMPTY
                ///
                if (!isLoading && weightTracks.isEmpty && error == null) WeightsEmpty(historyStep: historyStep),

                ///
                /// LOADING
                ///
                if (isLoading) const WeightsLoading(),

                ///
                /// ERROR
                ///
                if (!isLoading && error != null)
                  WeightsError(
                    historyStep: historyStep,
                    error: error,
                  ),

                ///
                /// BOTTOM SPACING
                ///
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: getBottomSpacingWithFab(
                      context,
                      fabHeight: !isLoading && weightTracks.isNotEmpty ? fabSize : 0,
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
