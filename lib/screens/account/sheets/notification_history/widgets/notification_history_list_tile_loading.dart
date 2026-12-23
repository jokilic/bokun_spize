import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../constants/constants.dart';
import '../../../../../constants/durations.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../util/color.dart';

class NotificationHistoryListTileLoading extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final lineDecoration = BoxDecoration(
      borderRadius: BorderRadius.circular(4),
      color: context.colors.scaffoldBackground.withValues(alpha: 0.5),
    );

    return Container(
      margin: const EdgeInsets.symmetric(
        horizontal: marginHorizontal,
        vertical: 8,
      ),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(listTileRadius),
        color: context.colors.listTileBackground.withValues(alpha: 0.5),
      ),
      child: Animate(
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
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: listTileIconRadius,
              width: listTileIconRadius,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: getRandomPrimaryColor().withValues(alpha: 0.5),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    decoration: lineDecoration,
                    height: 20,
                    width: 128,
                  ),
                  const SizedBox(height: 8),
                  Container(
                    decoration: lineDecoration,
                    height: 12,
                    width: double.infinity,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    decoration: lineDecoration,
                    height: 12,
                    width: 88,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
