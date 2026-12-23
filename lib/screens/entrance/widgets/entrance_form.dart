import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/durations.dart';

class EntranceForm extends StatelessWidget {
  final int firstStep;
  final List<Widget> children;

  const EntranceForm({
    required this.firstStep,
    required this.children,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (index, child) in children.indexed) ...[
        if (index > 0) SizedBox(height: index == children.length - 1 ? 32 : 4),
        Animate(
          delay: BokunSpizeDurations.stateTransitionStagger * (firstStep + index),
          effects: const [
            FadeEffect(
              duration: BokunSpizeDurations.animation,
              curve: Curves.easeOut,
            ),
            MoveEffect(
              begin: Offset(0, 10),
              end: Offset.zero,
              duration: BokunSpizeDurations.animation,
              curve: Curves.easeOutCubic,
            ),
          ],
          child: child,
        ),
      ],
    ],
  );
}
