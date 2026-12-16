import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../models/steps_with_date/steps_with_date.dart';
import '../../../theme/extensions.dart';
import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'walks_list_tile.dart';

class WalksSuccess extends StatelessWidget {
  final List<StepsWithDate> stepsWithDate;
  final int visibleCount;
  final bool isWalking;

  const WalksSuccess({
    required this.stepsWithDate,
    required this.visibleCount,
    required this.isWalking,
  });

  /// Limit rendered rows while retaining older entries for the last visible comparison
  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      ///
      /// STEPS TITLE
      ///
      SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: marginHorizontal,
          vertical: 12,
        ),
        sliver: SliverToBoxAdapter(
          child: Animate(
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
            child: Text(
              'recentLogs'.tr(),
              style: context.textStyles.successStateTitle,
            ),
          ),
        ),
      ),

      ///
      /// STEPS LIST
      ///
      BokunSpizeAnimatedSliverList(
        itemCount: visibleCount,
        itemKey: (index) => ValueKey(
          stepsWithDate[index].dateTime.microsecondsSinceEpoch,
        ),
        itemBuilder: (context, index) {
          final stepWithDate = stepsWithDate[index];

          final previousStepsWithDate = index + 1 < stepsWithDate.length ? stepsWithDate[index + 1] : null;

          final isToday = DateUtils.isSameDay(
            stepWithDate.dateTime,
            DateTime.now(),
          );

          return WalksListTile(
            onPressed: () {},
            stepWithDate: stepWithDate,
            previousStepsWithDate: previousStepsWithDate,
            isToday: isToday,
            isWalking: isToday && isWalking,
          );
        },
      ),
    ],
  );
}
