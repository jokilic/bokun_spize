import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:health/health.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../constants/durations.dart';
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
import '../../util/steps_with_date.dart';
import '../../util/tracking.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/navigation_bar_widget.dart';
import '../account/sheets/paywall/paywall_controller.dart';
import '../account/sheets/paywall/paywall_sheet.dart';
import 'walks_controller.dart';
import 'widgets/walks_app_bar.dart';
import 'widgets/walks_empty.dart';
import 'widgets/walks_error.dart';
import 'widgets/walks_graph.dart';
import 'widgets/walks_loading.dart';
import 'widgets/walks_success.dart';

class WalksScreen extends WatchingStatefulWidget {
  @override
  State<WalksScreen> createState() => _WalksScreenState();
}

class _WalksScreenState extends State<WalksScreen> {
  @override
  void initState() {
    super.initState();

    final remoteConfig = getIt.get<RemoteConfigService>();
    final calendarDays = effectiveCalendarDays(
      savedDays: getIt.get<StorageService>().value.calendarDays.walksCalendarDays,
      isPlus: getIt.get<SubscriptionsService>().value.status == SubscriptionStatus.subscribed,
      freeLimit: remoteConfig.value.maxFreeCalendarDays,
    );

    registerIfNotInitialized<WalksController>(
      () => WalksController(
        health: Health(),
        remoteConfig: remoteConfig,
        calendarDays: calendarDays,
      ),
      afterRegister: (controller) => controller.init(),
    ).resumeStepsRefresh();
  }

  @override
  void dispose() {
    getIt.get<WalksController>().pauseStepsRefresh();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final storageService = getIt.get<StorageService>();
    final walksController = getIt.get<WalksController>();

    final state = watchIt<WalksController>().value;

    final error = state.error;
    final isLoading = state.isLoading;
    final isHistoryLoading = state.isHistoryLoading;
    final permissionAuthorized = state.permissionAuthorized;

    final isWalking = state.isWalking;

    final maxFreeCalendarDays = watchPropertyValue<RemoteConfigService, int>(
      (service) => service.value.maxFreeCalendarDays,
    );
    final savedCalendarDays = watchPropertyValue<StorageService, int>(
      (service) => service.value.calendarDays.walksCalendarDays,
    );
    final subscriptions = getIt.get<SubscriptionsService>();
    final isPlus = watchPropertyValue<SubscriptionsService, bool>(
      (service) => service.value.status == SubscriptionStatus.subscribed,
      target: subscriptions,
    );
    final calendarDays = effectiveCalendarDays(
      savedDays: savedCalendarDays,
      isPlus: isPlus,
      freeLimit: maxFreeCalendarDays,
    );

    final stepsWithDate = [...?state.stepsWithDate]
      ..sort(
        (a, b) => b.dateTime.compareTo(a.dateTime),
      );
    final latestStepsWithDate = stepsWithDate.firstOrNull;

    final currentDateTime = DateTime.now();
    final completedStepsWithDate = stepsWithDate
        .where(
          (stepWithDate) => !DateUtils.isSameDay(
            stepWithDate.dateTime,
            currentDateTime,
          ),
        )
        .toList();
    final latestCompletedStepsWithDate = completedStepsWithDate.firstOrNull;

    /// Skip the graph step when there is too little history to display it
    final historyStep = isLoading || isHistoryLoading || completedStepsWithDate.length >= 2 ? 2 : 1;

    final showRefreshButton = !isLoading && (stepsWithDate.isEmpty || (error != null || permissionAuthorized == false));

    final comparison = getDailyComparison(
      history: completedStepsWithDate.map(
        (entry) => (
          date: entry.dateTime,
          value: entry.steps,
        ),
      ),
      calendarDays: calendarDays == allWalksCalendarDays ? null : calendarDays,
    );
    final comparisonLabel = comparison == null
        ? null
        : getComparisonLabel(
            comparison: comparison,
            languageCode: context.locale.languageCode,
          );

    final comparisonDate = latestCompletedStepsWithDate?.dateTime;
    final yesterday = DateTime(
      currentDateTime.year,
      currentDateTime.month,
      currentDateTime.day - 1,
    );
    final comparisonDay = comparisonDate == null
        ? null
        : DateUtils.isSameDay(comparisonDate, yesterday)
        ? 'yesterday'.tr()
        : getDateString(
            date: comparisonDate,
            dateFormat: 'd MMM',
            languageCode: context.locale.languageCode,
            useTodayYesterdayTomorrow: false,
            includeYearIfNotCurrentYear: true,
          );

    return ColoredBox(
      color: context.colors.scaffoldBackground,
      child: Scaffold(
        bottomNavigationBar: NavigationBarWidget(),
        floatingActionButton: showRefreshButton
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
                    heroTag: const ValueKey('walks-fab'),
                    elevation: 0,
                    backgroundColor: context.colors.fat,
                    foregroundColor: context.colors.listTileBackground,
                    splashColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                    hoverColor: Colors.transparent,
                    focusColor: Colors.transparent,
                    shape: const CircleBorder(),
                    onPressed: () {
                      withLightImpact();
                      walksController.refreshSteps();
                    },
                    child: PhosphorIcon(
                      PhosphorIconsBold.arrowClockwise,
                      color: context.colors.buttonText,
                      size: 32,
                    ),
                  ),
                ),
              )
            : null,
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
                WalksAppBar(
                  isLoading: isLoading,
                  isHistoryLoading: isHistoryLoading,
                  dayString: latestStepsWithDate != null
                      ? getDateString(
                          date: latestStepsWithDate.dateTime,
                          dateFormat: 'EEEE, dd MMM',
                          languageCode: context.locale.languageCode,
                          includeYearIfNotCurrentYear: true,
                        )
                      : 'walksErrorNoSteps'.tr(),
                  currentSteps: latestStepsWithDate?.steps,
                  stepsChange: comparison?.change,
                  comparisonLabel: comparisonLabel == null || comparisonDay == null ? null : '$comparisonDay $comparisonLabel',
                ),

                ///
                /// GRAPH
                ///
                WalksGraph(
                  isLoading: isLoading || isHistoryLoading,
                  isPlus: isPlus,
                  onSelectedDays: (newWalksCalendarDays) {
                    withLightImpact();

                    /// Checks if [PaywallSheet] should be shown
                    final showPaywall =
                        !isFreeCalendarRange(
                          days: newWalksCalendarDays,
                          freeLimit: maxFreeCalendarDays,
                        ) &&
                        subscriptions.value.status != SubscriptionStatus.subscribed;

                    /// Open the paywall for a locked range
                    if (showPaywall) {
                      showBlurredModalBottomSheet<bool>(
                        sheet: SheetName.paywall,
                        context: context,
                        builder: (_) => const PaywallSheet(source: PaywallSource.walks),
                      );
                      return;
                    }

                    if (calendarDays != newWalksCalendarDays) {
                      track(
                        AnalyticsEvent.walksRangeChanged,
                        parameters: {
                          'range': newWalksCalendarDays.toString(),
                        },
                      );
                    }

                    /// Save the available range
                    storageService.setWalksCalendarDays(newWalksCalendarDays);
                  },
                  dayEntries: walksController.calendarDayOptions,
                  stepsWithDate: completedStepsWithDate,
                  calendarDays: calendarDays,
                  maxFreeCalendarDays: maxFreeCalendarDays,
                ),

                ///
                /// SUCCESS
                ///
                if (stepsWithDate.isNotEmpty)
                  WalksSuccess(
                    historyStep: historyStep,
                    stepsWithDate: stepsWithDate,
                    visibleCount: countEntriesInRange(
                      entries: stepsWithDate,
                      dateOf: (entry) => entry.dateTime,
                      calendarDays: calendarDays == allWalksCalendarDays ? null : calendarDays,
                    ),
                    isWalking: isWalking,
                  ),

                ///
                /// EMPTY
                ///
                if (!isLoading && stepsWithDate.isEmpty && error == null) WalksEmpty(historyStep: historyStep),

                ///
                /// LOADING
                ///
                if (isLoading) WalksLoading(),

                ///
                /// ERROR
                ///
                if (!isLoading && (error != null || (permissionAuthorized != null && !permissionAuthorized)))
                  WalksError(
                    historyStep: historyStep,
                    error: error ?? 'walksErrorProperPermissionNotGranted'.tr(),
                    permissionAuthorized: permissionAuthorized,
                  ),

                ///
                /// BOTTOM SPACING
                ///
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: getBottomSpacingWithFab(
                      context,
                      fabHeight: showRefreshButton && stepsWithDate.isNotEmpty ? fabSize : 0,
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
