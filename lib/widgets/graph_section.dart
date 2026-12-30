import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../constants/constants.dart';
import '../constants/durations.dart';
import '../theme/extensions.dart';
import '../util/date_time.dart';
import '../util/haptics.dart';

class GraphSection extends WatchingWidget {
  final bool isLoading;
  final bool hasEnoughData;
  final bool isPlus;
  final ValueChanged<int> onSelectedDays;
  final List<int> dayEntries;
  final int calendarDays;
  final String Function(int) dayLabel;
  final double buttonSkeletonHeight;
  final Widget chart;
  final int maxFreeCalendarDays;

  const GraphSection({
    required this.isLoading,
    required this.hasEnoughData,
    required this.isPlus,
    required this.onSelectedDays,
    required this.dayEntries,
    required this.calendarDays,
    required this.dayLabel,
    required this.buttonSkeletonHeight,
    required this.chart,
    required this.maxFreeCalendarDays,
  });

  @override
  Widget build(BuildContext context) {
    final showChart = createOnce(
      () => ValueNotifier(false),
      dispose: (notifier) => notifier.dispose(),
    );

    return SliverToBoxAdapter(
      child: Animate(
        delay: BokunSpizeDurations.stateTransitionStagger,
        onPlay: (_) => showChart.value = true,
        effects: const [
          FadeEffect(
            duration: BokunSpizeDurations.stateTransition,
            curve: Curves.easeOut,
          ),
          MoveEffect(
            begin: Offset(0, 12),
            end: Offset.zero,
            duration: BokunSpizeDurations.stateTransition,
            curve: Curves.easeOutCubic,
          ),
        ],
        child: buildGraph(
          context,
          showChart: showChart,
          freeLimit: maxFreeCalendarDays,
        ),
      ),
    );
  }

  /// Keep loading and range changes independent of the initial entrance
  Widget buildGraph(
    BuildContext context, {
    required ValueListenable<bool> showChart,
    required int freeLimit,
  }) => AnimatedSwitcher(
    duration: BokunSpizeDurations.stateTransition,
    switchInCurve: Curves.easeInOutCubic,
    switchOutCurve: Curves.easeInOutCubic,
    transitionBuilder: (child, animation) => buildVisibilityTransition(
      child,
      animation: animation,
    ),
    child: isLoading || hasEnoughData
        ? Padding(
            padding: const EdgeInsets.fromLTRB(
              marginHorizontal,
              12,
              marginHorizontal,
              28,
            ),
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    IgnorePointer(
                      ignoring: isLoading,
                      child: AnimatedOpacity(
                        opacity: isLoading ? 0 : 1,
                        duration: BokunSpizeDurations.animation,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 34),
                          child: buildHeader(
                            context,
                            freeLimit: freeLimit,
                          ),
                        ),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: BokunSpizeDurations.animation,
                      child: isLoading
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                buildSkeleton(
                                  context,
                                  width: 144,
                                  height: 30,
                                  radius: 4,
                                ),
                                buildSkeleton(
                                  context,
                                  width: 104,
                                  height: buttonSkeletonHeight,
                                  radius: 4,
                                ),
                              ],
                            )
                          : null,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                AspectRatio(
                  aspectRatio: 1.8,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(listTileRadius),
                    child: AnimatedSwitcher(
                      duration: BokunSpizeDurations.animation,
                      switchInCurve: Curves.easeOut,
                      switchOutCurve: Curves.easeIn,
                      child: isLoading
                          ? buildSkeleton(
                              context,
                              radius: listTileRadius,
                            )
                          : ColoredBox(
                              color: context.colors.listTileBackground.withValues(alpha: 0.5),
                              child: SizedBox.expand(
                                child: ValueListenableBuilder<bool>(
                                  valueListenable: showChart,
                                  builder: (context, visible, child) => visible ? chart : const SizedBox.shrink(),
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ),
          )
        : null,
  );

  /// Keep the top edge fixed while the list moves with the bottom edge
  static Widget buildVisibilityTransition(
    Widget child, {
    required Animation<double> animation,
  }) => SizeTransition(
    sizeFactor: animation,
    alignment: Alignment.topCenter,
    child: FadeTransition(
      opacity: animation,
      child: child,
    ),
  );

  /// Reuse the existing shimmer for the title, range selector and graph
  Widget buildSkeleton(
    BuildContext context, {
    required double radius,
    double? width,
    double? height,
  }) => Animate(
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
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: context.colors.listTileBackground.withValues(alpha: 0.5),
      ),
    ),
  );

  /// Show the selected range and keep locked options available for the paywall
  Widget buildHeader(
    BuildContext context, {
    required int freeLimit,
  }) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Text(
          'recentProgress'.tr(),
          style: context.textStyles.graphTitle,
        ),
      ),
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
        onOpened: withLightImpact,
        onSelected: onSelectedDays,
        itemBuilder: (context) {
          final itemStyle = context.textStyles.graphMenuItem;
          final lockedItemStyle = itemStyle.copyWith(
            color: (itemStyle.color ?? context.colors.text).withValues(alpha: 0.3),
          );

          /// Keep a custom free range selectable and leave the unbounded option last
          final options = [...dayEntries];

          if (!options.contains(freeLimit)) {
            final index = options.indexWhere(
              (days) => days > freeLimit || days == 0,
            );

            options.insert(
              index < 0 ? options.length : index,
              freeLimit,
            );
          }

          return [
            for (final days in options)
              PopupMenuItem<int>(
                value: days,
                child: Text(
                  dayLabel(days),
                  style:
                      isPlus ||
                          isFreeCalendarRange(
                            days: days,
                            freeLimit: freeLimit,
                          )
                      ? itemStyle
                      : lockedItemStyle,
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
                  dayLabel(calendarDays),
                  style: context.textStyles.graphMenuButton,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
