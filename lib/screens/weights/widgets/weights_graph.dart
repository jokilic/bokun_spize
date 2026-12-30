import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/durations.dart';
import '../../../models/weight_track/weight_track.dart';
import '../../../theme/extensions.dart';
import '../../../util/date_time.dart';
import '../../../util/weight_track.dart';
import '../../../widgets/graph_section.dart';

class WeightsGraph extends StatelessWidget {
  final bool isLoading;
  final bool isPlus;
  final Function(int newDays) onSelectedDays;
  final List<int> dayEntries;
  final List<WeightTrack> weightTracks;
  final int calendarDays;
  final int maxFreeCalendarDays;

  const WeightsGraph({
    required this.isLoading,
    required this.isPlus,
    required this.onSelectedDays,
    required this.dayEntries,
    required this.weightTracks,
    required this.calendarDays,
    required this.maxFreeCalendarDays,
  });

  @override
  Widget build(BuildContext context) => GraphSection(
    isLoading: isLoading,
    hasEnoughData: weightTracks.length >= 2,
    isPlus: isPlus,
    onSelectedDays: onSelectedDays,
    dayEntries: dayEntries,
    calendarDays: calendarDays,
    maxFreeCalendarDays: maxFreeCalendarDays,
    dayLabel: (days) => 'calendarDays'.tr(
      args: ['$days'],
    ),
    buttonSkeletonHeight: 30,
    chart: WeightsGraphWidget(
      weightTracks: weightTracks,
      calendarDays: calendarDays,
    ),
  );
}

class WeightsGraphWidget extends StatefulWidget {
  final List<WeightTrack> weightTracks;
  final int calendarDays;

  const WeightsGraphWidget({
    required this.weightTracks,
    required this.calendarDays,
  });

  @override
  State<WeightsGraphWidget> createState() => WeightsGraphWidgetState();
}

class WeightsGraphWidgetState extends State<WeightsGraphWidget> with SingleTickerProviderStateMixin {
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

    lineAnimationController.forward();
  }

  /// Replay the reveal when the displayed range changes
  @override
  void didUpdateWidget(covariant WeightsGraphWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    final oldVisibleWeightTracks = getWeightTracksForGraph(
      weightTracks: oldWidget.weightTracks,
      calendarDays: oldWidget.calendarDays,
    );
    final visibleWeightTracks = getWeightTracksForGraph(
      weightTracks: widget.weightTracks,
      calendarDays: widget.calendarDays,
    );

    final haveVisibleWeightTracksChanged = !listEquals(
      oldVisibleWeightTracks,
      visibleWeightTracks,
    );

    final shouldRestartAnimation = oldWidget.calendarDays != widget.calendarDays || haveVisibleWeightTracksChanged;

    if (shouldRestartAnimation) {
      lineAnimationController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    lineAnimationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visibleWeightTracks = getWeightTracksForGraph(
      weightTracks: widget.weightTracks,
      calendarDays: widget.calendarDays,
    );

    if (visibleWeightTracks.isEmpty) {
      return Center(
        child: Text(
          'weightsNoWeightTracks'.tr(),
          style: context.textStyles.graphNoData,
        ),
      );
    }

    return AnimatedBuilder(
      animation: lineAnimation,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        child: buildLineChart(
          weightTracks: visibleWeightTracks,
          calendarDays: widget.calendarDays,
          animationProgress: lineAnimation.value,
          context: context,
        ),
      ),
    );
  }

  /// Builds the line chart at the current left-to-right reveal progress
  Widget buildLineChart({
    required List<WeightTrack> weightTracks,
    required int calendarDays,
    required double animationProgress,
    required BuildContext context,
  }) {
    final lastDateTime = weightTracks.last.dateTime;
    final firstDateTime = DateTime(
      lastDateTime.year,
      lastDateTime.month,
      lastDateTime.day - calendarDays + 1,
    );

    final timeSpan = lastDateTime.difference(firstDateTime);
    final timeSpanInDays = timeSpan.inMilliseconds / Duration.millisecondsPerDay;

    final hasSinglePosition = timeSpanInDays <= 0;
    final isSingleDay = DateUtils.isSameDay(firstDateTime, lastDateTime);

    /// The X values represent elapsed days so entries keep their real spacing
    final spots = weightTracks.map((weightTrack) {
      final elapsedTime = weightTrack.dateTime.difference(firstDateTime);
      final elapsedDays = elapsedTime.inMilliseconds / Duration.millisecondsPerDay;

      return FlSpot(
        hasSinglePosition ? 0 : elapsedDays.clamp(0, timeSpanInDays).toDouble(),
        weightTrack.weight,
      );
    }).toList();
    final animatedSpots = buildAnimatedSpots(
      spots: spots,
      progress: animationProgress,
    );

    final weights = weightTracks.map(
      (weightTrack) => weightTrack.weight,
    );

    final minimumWeight = weights.reduce((a, b) => a < b ? a : b);
    final maximumWeight = weights.reduce((a, b) => a > b ? a : b);

    final weightRange = maximumWeight - minimumWeight;
    final weightPadding = weightRange > 2 ? weightRange * 0.45 : 1.0;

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

    final lineEndColor = Color.lerp(
      context.colors.carbs,
      context.colors.carbs.withValues(alpha: 0.25),
      0.75,
    )!;

    return LineChart(
      LineChartData(
        minX: chartMinX,
        maxX: chartMaxX,
        minY: minimumWeight - weightPadding,
        maxY: maximumWeight + weightPadding,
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
            getTooltipColor: (touchedSpot) => context.colors.carbs,
            getTooltipItems: (touchedSpots) => touchedSpots.map(
              (touchedSpot) {
                final weightTrack = weightTracks[touchedSpot.spotIndex];

                final date = getDateString(
                  date: weightTrack.dateTime,
                  dateFormat: 'dd MMM',
                  useTodayYesterdayTomorrow: false,
                  languageCode: context.locale.languageCode,
                  includeYearIfNotCurrentYear: true,
                );

                return LineTooltipItem(
                  date,
                  context.textStyles.graphTooltipDate,
                  children: [
                    const TextSpan(text: '\n'),
                    TextSpan(
                      text: '${weightTrack.weight.toStringAsFixed(1)} ${'kilogram'.tr()}',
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
                    color: context.colors.carbs.withValues(alpha: 0.25),
                    strokeWidth: 3.5,
                  ),
                  FlDotData(
                    getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                      radius: 4.5,
                      color: context.colors.carbs,
                      strokeWidth: 6,
                      strokeColor: context.colors.carbs.withValues(alpha: 0.25),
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
            preventCurveOvershootingThreshold: weightRange > 0 ? weightRange : 1,
            isStrokeCapRound: true,
            isStrokeJoinRound: true,
            barWidth: 3.5,
            gradientArea: LineChartGradientArea.wholeChart,
            gradient: LinearGradient(
              colors: [
                context.colors.carbs,
                lineEndColor,
              ],
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  context.colors.carbs.withValues(alpha: 0.16),
                  context.colors.carbs.withValues(alpha: 0),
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
                color: context.colors.carbs,
                strokeWidth: 6,
                strokeColor: context.colors.carbs.withValues(alpha: 0.25),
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
