import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../constants/constants.dart';
import '../../../../../theme/extensions.dart';

class PaywallSheetListTile extends StatelessWidget {
  final Function() onPressed;
  final Color color;
  final IconData icon;
  final String title;
  final String subtitle;

  const PaywallSheetListTile({
    required this.onPressed,
    required this.color,
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(listTileRadius),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(listTileRadius),
      highlightColor: context.colors.listTileBackground.withValues(alpha: 0.5),
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(listTileRadius),
          color: context.colors.listTileBackground.withValues(alpha: 0.5),
        ),
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            ///
            /// ICON
            ///
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: Container(
                width: listTileIconRadius,
                height: listTileIconRadius,
                alignment: Alignment.center,
                color: color.withValues(alpha: 0.25),
                child: PhosphorIcon(
                  icon,
                  color: color,
                  size: listTileIconRadius / 2,
                ),
              ),
            ),
            const SizedBox(width: 20),

            ///
            /// TEXT
            ///
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ///
                  /// TITLE
                  ///
                  Text(
                    title,
                    style: context.textStyles.listTileTitle,
                  ),
                  const SizedBox(height: 2),

                  ///
                  /// SUBTITLE
                  ///
                  Text(
                    subtitle,
                    style: context.textStyles.listTileSubtitle,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
