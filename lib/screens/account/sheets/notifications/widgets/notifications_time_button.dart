import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../theme/extensions.dart';

class NotificationsTimeButton extends StatelessWidget {
  final String time;
  final VoidCallback onPressed;

  const NotificationsTimeButton({
    required this.time,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => ElevatedButton.icon(
    onPressed: onPressed,
    icon: PhosphorIcon(
      PhosphorIconsBold.clock,
      color: context.colors.text,
      size: 18,
    ),
    style: ElevatedButton.styleFrom(
      elevation: 0,
      shape: const StadiumBorder(),
      textStyle: context.textStyles.smallButton,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 8,
      ),
      backgroundColor: context.colors.scaffoldBackground.withValues(alpha: 0.5),
      foregroundColor: context.colors.text,
    ),
    label: Text(
      time,
      textAlign: TextAlign.center,
    ),
  );
}
