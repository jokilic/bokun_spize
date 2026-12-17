import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../constants/constants.dart';
import '../../../../../theme/extensions.dart';

class NotificationsPermissionTile extends StatelessWidget {
  final bool permissionGranted;
  final String permissionStatusText;
  final VoidCallback? onPressed;

  const NotificationsPermissionTile({
    required this.permissionGranted,
    required this.permissionStatusText,
    required this.onPressed,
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
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(listTileRadius),
          color: context.colors.listTileBackground.withValues(alpha: 0.5),
        ),
        child: Row(
          crossAxisAlignment: permissionGranted ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            ///
            /// ICON
            ///
            ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: PhosphorIcon(
                permissionGranted ? PhosphorIconsBold.checkFat : PhosphorIconsBold.warningOctagon,
                color: permissionGranted ? context.colors.protein : context.colors.delete,
                size: listTileIconRadius / 2.5,
              ),
            ),
            const SizedBox(width: 12),

            ///
            /// TEXT
            ///
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    permissionStatusText,
                    style: context.textStyles.infoCardTitle.copyWith(
                      color: permissionGranted ? context.colors.protein : context.colors.delete,
                    ),
                  ),
                  if (!permissionGranted) ...[
                    const SizedBox(height: 4),
                    Text(
                      'notificationsPermissionBlocked'.tr(),
                      style: context.textStyles.infoCardDescription,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
