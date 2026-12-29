import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../models/weight_track/weight_track.dart';
import '../../../theme/extensions.dart';
import '../../../util/haptics.dart';
import '../../../util/weight_track.dart';
import '../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'weights_list_tile.dart';

class WeightsSuccess extends StatelessWidget {
  final int historyStep;
  final List<WeightTrack> weightTracks;
  final int visibleCount;
  final Function(WeightTrack weightTrack) onDeletePressed;

  const WeightsSuccess({
    required this.historyStep,
    required this.weightTracks,
    required this.visibleCount,
    required this.onDeletePressed,
  });

  /// Limit rendered rows while retaining older entries for the last visible comparison
  @override
  Widget build(BuildContext context) => SliverMainAxisGroup(
    slivers: [
      ///
      /// WEIGHTS TITLE
      ///
      SliverPadding(
        padding: const EdgeInsets.symmetric(
          horizontal: marginHorizontal,
          vertical: 12,
        ),
        sliver: SliverToBoxAdapter(
          child: Animate(
            delay: BokunSpizeDurations.stateTransitionStagger * historyStep,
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
      /// WEIGHTS LIST
      ///
      BokunSpizeAnimatedSliverList(
        staggerOffset: historyStep + 1,
        itemCount: visibleCount,
        itemKey: (index) => ValueKey(
          weightTracks[index].id,
        ),
        findChildIndexCallback: (key) {
          final index = weightTracks.indexWhere(
            (weightTrack) => ValueKey(weightTrack.id) == key,
          );
          return index == -1 || index >= visibleCount ? null : index;
        },
        itemBuilder: (context, index) {
          final weightTrack = weightTracks[index];

          final previousWeightChange = getPreviousWeightChange(
            weightTracks: weightTracks,
            weightTrack: weightTrack,
            index: index,
          );

          return WeightsListTile(
            onPressed: withLightImpact,
            onDeletePressed: () => onDeletePressed(weightTrack),
            weightTrack: weightTrack,
            weightChange: previousWeightChange,
            index: index,
          );
        },
      ),
    ],
  );
}
