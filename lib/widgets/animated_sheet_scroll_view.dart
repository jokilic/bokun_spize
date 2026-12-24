import 'package:material_ui/material_ui.dart';

import '../constants/durations.dart';

/// Animates sheet height as the visible slivers change
class AnimatedSheetScrollView extends StatelessWidget {
  final List<Widget> slivers;

  const AnimatedSheetScrollView({
    required this.slivers,
    super.key,
  });

  @override
  Widget build(BuildContext context) => AnimatedSize(
    alignment: Alignment.topCenter,
    duration: BokunSpizeDurations.animation,
    curve: Curves.easeOutCubic,
    child: CustomScrollView(
      shrinkWrap: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const BouncingScrollPhysics(),
      slivers: slivers,
    ),
  );
}
