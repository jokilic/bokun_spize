import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../theme/extensions.dart';
import '../../../widgets/animated_digit_widget.dart';

class WalksAppBar extends StatelessWidget {
  final bool isLoading;
  final bool isHistoryLoading;
  final String dayString;
  final int? currentSteps;
  final double? stepsChange;
  final int? stepsChangeWithinDays;
  final String? comparisonDay;

  const WalksAppBar({
    required this.isLoading,
    required this.isHistoryLoading,
    required this.dayString,
    required this.currentSteps,
    required this.stepsChange,
    required this.stepsChangeWithinDays,
    required this.comparisonDay,
  });

  @override
  Widget build(BuildContext context) => SliverAppBar.large(
    backgroundColor: context.colors.scaffoldBackground,
    elevation: 0,
    scrolledUnderElevation: 0,
    expandedHeight: 200,
    leadingWidth: double.infinity,
    leading: Padding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          ///
          /// ICON
          ///
          IconButton(
            onPressed: () {},
            icon: const PhosphorIcon(
              PhosphorIconsBold.footprints,
              size: 24,
            ),
            style: IconButton.styleFrom(
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(100),
              ),
              backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              foregroundColor: context.colors.fat,
              disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
              disabledForegroundColor: context.colors.fat,
            ),
          ),
          const SizedBox(width: 14),

          ///
          /// TITLE
          ///
          Flexible(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(100),
                color: context.colors.fat.withValues(alpha: 0.05),
              ),
              child: IconButton(
                onPressed: () {},
                icon: Text(
                  'walks'.tr(),
                  style: context.textStyles.appBarTitle.copyWith(
                    color: context.colors.fat,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
                style: IconButton.styleFrom(
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  backgroundColor: Colors.transparent,
                  foregroundColor: context.colors.fat,
                  disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  disabledForegroundColor: context.colors.fat,
                ),
              ),
            ),
          ),

          ///
          /// PLACEHOLDER ICON
          ///
          const SizedBox(width: 14),
          Opacity(
            opacity: 0,
            child: IgnorePointer(
              child: IconButton(
                onPressed: null,
                icon: const PhosphorIcon(
                  PhosphorIconsBold.magnifyingGlass,
                  size: 24,
                ),
                style: IconButton.styleFrom(
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.all(14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(100),
                  ),
                  backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  foregroundColor: context.colors.fat,
                  disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                  disabledForegroundColor: context.colors.fat,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    flexibleSpace: FlexibleSpaceBar(
      centerTitle: false,
      titlePadding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      title: FadingFlexibleTitle(
        isLoading: isLoading,
        isHistoryLoading: isHistoryLoading,
        dayString: dayString,
        currentSteps: currentSteps,
        stepsChange: stepsChange,
        stepsChangeWithinDays: stepsChangeWithinDays,
        comparisonDay: comparisonDay,
      ),
    ),
  );
}

class FadingFlexibleTitle extends StatelessWidget {
  final bool isLoading;
  final bool isHistoryLoading;
  final String dayString;
  final int? currentSteps;
  final double? stepsChange;
  final int? stepsChangeWithinDays;
  final String? comparisonDay;

  const FadingFlexibleTitle({
    required this.isLoading,
    required this.isHistoryLoading,
    required this.dayString,
    required this.currentSteps,
    required this.stepsChange,
    required this.stepsChangeWithinDays,
    required this.comparisonDay,
  });

  @override
  Widget build(BuildContext context) {
    final settings = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();

    if (settings == null) {
      return const SizedBox.shrink();
    }

    final delta = settings.maxExtent - settings.minExtent;
    final t = ((settings.currentExtent - settings.minExtent) / delta).clamp(0.0, 1.0);
    final opacity = Curves.easeIn.transform(t);

    final dy = Tween<double>(begin: 8, end: 0).transform(t);
    final comparisonDay = this.comparisonDay;

    final displayedChange = stepsChange?.round();

    final (changeIcon, changeColor) = switch (displayedChange ?? 0) {
      > 0 => (
        PhosphorIconsBold.trendUp,
        context.colors.protein,
      ),
      < 0 => (
        PhosphorIconsBold.trendDown,
        context.colors.delete,
      ),
      _ => (
        PhosphorIconsBold.minus,
        context.colors.text,
      ),
    };

    return Opacity(
      opacity: opacity,
      child: Transform.translate(
        offset: Offset(0, dy),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ///
            /// CURRENT STEPS
            ///
            Expanded(
              flex: 5,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ///
                  /// DAY LOADING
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
                        height: 10,
                        width: 64,
                      ),
                    )
                  ///
                  /// DAY
                  ///
                  else
                    Text(
                      dayString.toUpperCase(),
                      style: context.textStyles.appBarCaption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  if (isLoading) const SizedBox(height: 8),

                  ///
                  /// STEPS
                  ///
                  Wrap(
                    crossAxisAlignment: isLoading ? WrapCrossAlignment.end : WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      ///
                      /// VALUE LOADING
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
                              borderRadius: BorderRadius.circular(12),
                              color: context.colors.fat.withValues(alpha: 0.5),
                            ),
                            height: 34,
                            width: 28,
                          ),
                        )
                      ///
                      /// VALUE
                      ///
                      else
                        AnimatedDigitWidget(
                          value: currentSteps ?? 0,
                          loop: false,
                          curve: Curves.easeIn,
                          textStyle: context.textStyles.appBarPrimaryValue.copyWith(
                            color: context.colors.fat,
                          ),
                        ),

                      ///
                      /// UNIT LOADING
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
                          child: Transform.translate(
                            offset: const Offset(0, -2),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                color: context.colors.listTileBackground.withValues(alpha: 0.5),
                              ),
                              height: 10,
                              width: 32,
                            ),
                          ),
                        )
                      ///
                      /// UNIT
                      ///
                      else
                        Transform.translate(
                          offset: const Offset(0, 6),
                          child: Text(
                            'steps'.tr(),
                            style: context.textStyles.appBarValueUnit,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: isLoading ? 14 : 4),
                ],
              ),
            ),

            ///
            /// CHANGE WITHIN LAST X DAYS
            ///
            Expanded(
              flex: 4,
              child: Align(
                alignment: Alignment.topRight,
                heightFactor: 1,
                widthFactor: 1,
                child: AnimatedSwitcher(
                  duration: BokunSpizeDurations.stateTransition,
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: child,
                  ),
                  child: isHistoryLoading
                      ? Animate(
                          key: const ValueKey('walks-change-loading'),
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
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const SizedBox(height: 4),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: context.colors.fat.withValues(alpha: 0.5),
                                ),
                                height: 12,
                                width: 48,
                              ),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: context.colors.listTileBackground.withValues(alpha: 0.5),
                                ),
                                height: 8,
                                width: 56,
                              ),
                            ],
                          ),
                        )
                      : displayedChange != null && !isLoading
                      ? Column(
                          key: const ValueKey('walks-change-success'),
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                PhosphorIcon(
                                  changeIcon,
                                  color: changeColor,
                                  size: 16,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${displayedChange > 0 ? '+' : ''}$displayedChange',
                                  style: context.textStyles.appBarComparisonValue.copyWith(
                                    color: changeColor,
                                  ),
                                  textAlign: TextAlign.right,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (comparisonDay != null && stepsChangeWithinDays != null)
                              Text(
                                stepsChangeWithinDays == 1
                                    ? 'walksVsPreviousDay'.tr(
                                        args: [comparisonDay],
                                      )
                                    : 'walksVsPriorDays'.tr(
                                        args: [comparisonDay, '$stepsChangeWithinDays'],
                                      ),
                                style: context.textStyles.appBarComparisonUnit,
                                textAlign: TextAlign.right,
                              ),
                          ],
                        )
                      : const SizedBox.shrink(
                          key: ValueKey('walks-change-empty'),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
