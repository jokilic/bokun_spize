import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../models/steps_with_date/steps_with_date.dart';
import '../../../services/storage_service.dart';
import '../../../theme/extensions.dart';
import '../../../util/date_time.dart';
import '../../../util/steps_with_date.dart';

class WalksGraph extends StatelessWidget {
  final bool isLoading;
  final bool isPlus;
  final Function(int newDays) onSelectedDays;
  final List<int> dayEntries;
  final List<StepsWithDate> stepsWithDate;
  final int calendarDays;

  const WalksGraph({
    required this.isLoading,
    required this.isPlus,
    required this.onSelectedDays,
    required this.dayEntries,
    required this.stepsWithDate,
    required this.calendarDays,
  });

  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: marginHorizontal,
          vertical: 12,
        ),
        sliver: SliverToBoxAdapter(
          child: AnimatedSwitcher(
            duration: BokunSpizeDurations.stateTransition,
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: child,
            ),
            child: Row(
              key: ValueKey(isLoading),
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ///
                /// GRAPH TITLE LOADING
                ///
                if (isLoading)
                  Animate(
                    onPlay: (controller) => controller.loop(
                      reverse: true,
                      min: 0.6,
                    ),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.shimmer,
                        curve: Curves.easeIn,
                      ),
                    ],
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                      ),
                      height: 30,
                      width: 144,
                    ),
                  )
                ///
                /// GRAPH TITLE
                ///
                else
                  Expanded(
                    child: Text(
                      'recentProgress'.tr(),
                      style: context.textStyles.graphTitle,
                    ),
                  ),

                ///
                /// GRAPH BUTTON LOADING
                ///
                if (isLoading)
                  Animate(
                    onPlay: (controller) => controller.loop(
                      reverse: true,
                      min: 0.6,
                    ),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.shimmer,
                        curve: Curves.easeIn,
                      ),
                    ],
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                      ),
                      height: 32,
                      width: 104,
                    ),
                  )
                ///
                /// GRAPH BUTTON
                ///
                else
                  PopupMenuButton<int>(
                    menuPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    position: PopupMenuPosition.under,
                    offset: const Offset(0, 8),
                    elevation: 0,
                    color: context.colors.listTileBackground,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    onSelected: onSelectedDays,
                    itemBuilder: (context) {
                      final itemStyle = context.textStyles.graphMenuItem;
                      final lockedItemStyle = itemStyle.copyWith(
                        color: (itemStyle.color ?? context.colors.text).withValues(alpha: 0.3),
                      );

                      return [
                        for (final days in dayEntries)
                          PopupMenuItem<int>(
                            value: days,
                            child: Text(
                              getCalendarDaysLabel(days),
                              style: isPlus || days == StorageService.defaultCalendarDays ? itemStyle : lockedItemStyle,
                            ),
                          ),
                      ];
                    },
                    child: Container(
                      decoration: ShapeDecoration(
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                        shape: const StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 4, 16, 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            PhosphorIcon(
                              PhosphorIconsBold.caretDown,
                              color: context.colors.text,
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              getCalendarDaysLabel(calendarDays),
                              style: context.textStyles.graphMenuButton,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),

      ///
      /// SMALL LOADING SPACING
      ///
      if (isLoading)
        const SliverToBoxAdapter(
          child: SizedBox(height: 2),
        ),

      ///
      /// GRAPH
      ///
      WalksGraphWidget(
        isLoading: isLoading,
        stepsWithDate: stepsWithDate,
        calendarDays: calendarDays,
      ),
      const SliverToBoxAdapter(
        child: SizedBox(height: 20),
      ),
    ],
  );
}

class WalksGraphWidget extends StatefulWidget {
  final bool isLoading;
  final List<StepsWithDate> stepsWithDate;
  final int calendarDays;

  const WalksGraphWidget({
    required this.isLoading,
    required this.stepsWithDate,
    required this.calendarDays,
  });

  @override
  State<WalksGraphWidget> createState() => WalksGraphWidgetState();
}

class WalksGraphWidgetState extends State<WalksGraphWidget> with SingleTickerProviderStateMixin {
  late final AnimationController lineAnimationController;
  late final Animation<double> lineAnimation;

  @override
  void initState() {
    super.initState();

    lineAnimationController = AnimationController(
      duration: BokunSpizeDurations.stateTransition,
      vsync: this,
    );
    lineAnimation = CurvedAnimation(
      parent: lineAnimationController,
      curve: Curves.easeInOutCubic,
    );

    if (!widget.isLoading) {
      lineAnimationController.forward();
    }
  }

  @override
  void didUpdateWidget(covariant WalksGraphWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.isLoading) {
      lineAnimationController.reset();
      return;
    }

    final shouldRestartAnimation = oldWidget.isLoading || oldWidget.calendarDays != widget.calendarDays;

    if (shouldRestartAnimation) {
      lineAnimationController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    lineAnimationController.dispose();
    super.dispose();
  }

  /// Builds the graph container and its current loading or data state
  @override
  Widget build(BuildContext context) {
    final visibleStepsWithDate = getStepsWithDateForGraph(
      stepsWithDate: widget.stepsWithDate,
      calendarDays: widget.calendarDays,
    );

    return SliverPadding(
      padding: const EdgeInsets.symmetric(
        horizontal: marginHorizontal,
        vertical: 8,
      ),
      sliver: SliverToBoxAdapter(
        child: AspectRatio(
          aspectRatio: 1.8,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(listTileRadius),
            child: AnimatedSwitcher(
              duration: BokunSpizeDurations.stateTransition,
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: child,
              ),
              child: widget.isLoading
                  ? Animate(
                      key: const ValueKey('walks-graph-loading'),
                      onPlay: (controller) => controller.loop(
                        reverse: true,
                        min: 0.6,
                      ),
                      effects: const [
                        FadeEffect(
                          duration: BokunSpizeDurations.shimmer,
                          curve: Curves.easeIn,
                        ),
                      ],
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(listTileRadius),
                          color: context.colors.listTileBackground.withValues(alpha: 0.5),
                        ),
                      ),
                    )
                  : Container(
                      key: const ValueKey('walks-graph-success'),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(listTileRadius),
                        color: context.colors.listTileBackground.withValues(alpha: 0.5),
                      ),
                      child: visibleStepsWithDate.isEmpty
                          ? Center(
                              child: Text(
                                'walksNoStepData'.tr(),
                                style: context.textStyles.graphNoData,
                              ),
                            )
                          : AnimatedBuilder(
                              animation: lineAnimation,
                              builder: (context, child) => Padding(
                                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                                child: buildLineChart(
                                  stepsWithDate: visibleStepsWithDate,
                                  calendarDays: widget.calendarDays,
                                  animationProgress: lineAnimation.value,
                                  context: context,
                                ),
                              ),
                            ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  /// Builds the line chart at the current left-to-right reveal progress
  Widget buildLineChart({
    required List<StepsWithDate> stepsWithDate,
    required int calendarDays,
    required double animationProgress,
    required BuildContext context,
  }) {
    final lastDateTime = stepsWithDate.last.dateTime;
    final firstDateTime = calendarDays == allWalksCalendarDays
        ? stepsWithDate.first.dateTime
        : lastDateTime.subtract(
            Duration(days: calendarDays - 1),
          );

    final timeSpan = lastDateTime.difference(firstDateTime);
    final timeSpanInDays = timeSpan.inMilliseconds / Duration.millisecondsPerDay;

    final hasSinglePosition = timeSpanInDays <= 0;
    final isSingleDay = DateUtils.isSameDay(firstDateTime, lastDateTime);

    /// X values use elapsed days to retain gaps between calendar dates.
    final spots = stepsWithDate.map((stepWithDate) {
      final elapsedTime = stepWithDate.dateTime.difference(firstDateTime);
      final elapsedDays = elapsedTime.inMilliseconds / Duration.millisecondsPerDay;

      return FlSpot(
        hasSinglePosition ? 0 : elapsedDays.clamp(0, timeSpanInDays).toDouble(),
        stepWithDate.steps.toDouble(),
      );
    }).toList();
    final animatedSpots = buildAnimatedSpots(
      spots: spots,
      progress: animationProgress,
    );

    final stepTotals = stepsWithDate.map(
      (stepWithDate) => stepWithDate.steps,
    );
    final minimumSteps = stepTotals.reduce((a, b) => a < b ? a : b).toDouble();
    final maximumSteps = stepTotals.reduce((a, b) => a > b ? a : b).toDouble();
    final stepsRange = maximumSteps - minimumSteps;
    final stepsPadding = stepsRange > 1000 ? stepsRange * 0.25 : 500.0;

    // Compare date fields as whole days across daylight-saving transitions
    final firstCalendarDate = DateTime.utc(
      firstDateTime.year,
      firstDateTime.month,
      firstDateTime.day,
    );
    final lastCalendarDate = DateTime.utc(
      lastDateTime.year,
      lastDateTime.month,
      lastDateTime.day,
    );
    final calendarDaySpan = lastCalendarDate.difference(firstCalendarDate).inDays;

    final titleCount = switch (calendarDaySpan) {
      >= 3 => 4,
      2 => 3,
      1 => 2,
      _ => 1,
    };
    final titleInterval = titleCount > 1 ? timeSpanInDays / (titleCount - 1) : 1.0;

    final chartMinX = hasSinglePosition ? -1.0 : 0.0;
    final chartMaxX = hasSinglePosition ? 1.0 : timeSpanInDays;
    final chartMinY = (minimumSteps - stepsPadding).clamp(0.0, double.infinity).toDouble();

    final lineEndColor = Color.lerp(
      context.colors.fat,
      context.colors.fat.withValues(alpha: 0.25),
      0.75,
    )!;

    return LineChart(
      LineChartData(
        minX: chartMinX,
        maxX: chartMaxX,
        minY: chartMinY,
        maxY: maximumSteps + stepsPadding,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: animationProgress >= 1,
          touchSpotThreshold: double.infinity,
          touchTooltipData: LineTouchTooltipData(
            tooltipBorderRadius: BorderRadius.circular(100),
            tooltipMargin: 12,
            maxContentWidth: 160,
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (touchedSpot) => context.colors.fat,
            getTooltipItems: (touchedSpots) => touchedSpots.map(
              (touchedSpot) {
                final stepWithDate = stepsWithDate[touchedSpot.spotIndex];

                final date = getDateString(
                  date: stepWithDate.dateTime,
                  dateFormat: 'dd MMM',
                  useTodayYesterdayTomorrow: false,
                  languageCode: context.locale.languageCode,
                  includeYearIfNotCurrentYear: true,
                );

                final steps = stepWithDate.steps.round().toStringAsFixed(0);

                return LineTooltipItem(
                  date,
                  context.textStyles.graphTooltipDate,
                  children: [
                    const TextSpan(text: '\n'),
                    TextSpan(
                      text: 'walksSteps'.tr(
                        args: [steps],
                      ),
                      style: context.textStyles.graphTooltipValue,
                    ),
                  ],
                );
              },
            ).toList(),
          ),
          getTouchedSpotIndicator: (barData, spotIndexes) => spotIndexes
              .map(
                (spotIndex) => TouchedSpotIndicatorData(
                  FlLine(
                    color: context.colors.fat.withValues(alpha: 0.25),
                    strokeWidth: 3.5,
                  ),
                  FlDotData(
                    getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                      radius: 4.5,
                      color: context.colors.fat,
                      strokeWidth: 6,
                      strokeColor: context.colors.fat.withValues(alpha: 0.25),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        titlesData: FlTitlesData(
          leftTitles: const AxisTitles(),
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: titleInterval,
              getTitlesWidget: (value, meta) => buildBottomTitle(
                context: context,
                value: value,
                meta: meta,
                firstDateTime: firstDateTime,
                lastDateTime: lastDateTime,
                hasSinglePosition: hasSinglePosition,
                isSingleDay: isSingleDay,
                labelColor: context.colors.text,
                languageCode: context.locale.languageCode,
              ),
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            curveSmoothness: 0.15,
            spots: animatedSpots,
            isCurved: animatedSpots.length > 2,
            preventCurveOverShooting: true,
            preventCurveOvershootingThreshold: stepsRange > 0 ? stepsRange : 1,
            isStrokeCapRound: true,
            isStrokeJoinRound: true,
            barWidth: 3.5,
            gradientArea: LineChartGradientArea.wholeChart,
            gradient: LinearGradient(
              colors: [
                context.colors.fat,
                lineEndColor,
              ],
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context.colors.fat.withValues(alpha: 0.16),
                  context.colors.fat.withValues(alpha: 0),
                ],
              ),
            ),
            dotData: FlDotData(
              checkToShowDot: (spot, barData) => identical(
                spot,
                barData.spots.last,
              ),
              getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                radius: 4.5,
                color: context.colors.fat,
                strokeWidth: 6,
                strokeColor: context.colors.fat.withValues(alpha: 0.25),
              ),
            ),
          ),
        ],
      ),
      duration: Duration.zero,
    );
  }

  /// Returns the visible portion of the line for the current animation frame
  List<FlSpot> buildAnimatedSpots({
    required List<FlSpot> spots,
    required double progress,
  }) {
    if (spots.length <= 1 || progress >= 1) {
      return spots;
    }

    if (progress <= 0) {
      return [spots.first];
    }

    final firstX = spots.first.x;
    final lastX = spots.last.x;

    if (lastX <= firstX) {
      return [spots.first];
    }

    final revealX = firstX + (lastX - firstX) * progress;
    final visibleSpots = <FlSpot>[spots.first];

    for (var index = 1; index < spots.length; index++) {
      final previousSpot = spots[index - 1];
      final currentSpot = spots[index];

      if (currentSpot.x <= revealX) {
        visibleSpots.add(currentSpot);
        continue;
      }

      final segmentWidth = currentSpot.x - previousSpot.x;

      if (segmentWidth > 0 && previousSpot.x < revealX) {
        final segmentProgress = (revealX - previousSpot.x) / segmentWidth;
        final revealY = previousSpot.y + (currentSpot.y - previousSpot.y) * segmentProgress;

        visibleSpots.add(
          FlSpot(revealX, revealY),
        );
      }

      break;
    }

    return visibleSpots;
  }

  /// Builds a bottom-axis date label for the visible graph range
  Widget buildBottomTitle({
    required BuildContext context,
    required double value,
    required TitleMeta meta,
    required DateTime firstDateTime,
    required DateTime lastDateTime,
    required bool hasSinglePosition,
    required bool isSingleDay,
    required Color labelColor,
    required String languageCode,
  }) {
    final isSinglePositionTitle = hasSinglePosition && value.abs() < 0.001;
    final isLastTitle = (value - meta.max).abs() < 0.001;

    if (hasSinglePosition && !isSinglePositionTitle || !hasSinglePosition && isSingleDay && !isLastTitle) {
      return const SizedBox.shrink();
    }

    final dateTime = hasSinglePosition || isLastTitle
        ? lastDateTime
        : firstDateTime.add(
            Duration(
              milliseconds: (value * Duration.millisecondsPerDay).round(),
            ),
          );

    final label = getDateString(
      date: dateTime,
      dateFormat: 'dd MMM',
      languageCode: languageCode,
      includeYearIfNotCurrentYear: true,
    ).toUpperCase();

    return SideTitleWidget(
      meta: meta,
      fitInside: SideTitleFitInsideData.fromTitleMeta(
        meta,
        distanceFromEdge: 2,
      ),
      child: Text(
        label,
        style: context.textStyles.graphAxisLabel.copyWith(
          color: labelColor.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}
