import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../constants/constants.dart';
import '../../../constants/durations.dart';
import '../../../theme/extensions.dart';

class AccountSheetListTile extends StatelessWidget {
  final Function() onPressed;
  final bool isActive;
  final Color color;
  final IconData? icon;
  final String? emojiIcon;
  final String title;
  final String subtitle;

  const AccountSheetListTile({
    required this.onPressed,
    required this.isActive,
    required this.color,
    required this.title,
    required this.subtitle,
    this.icon,
    this.emojiIcon,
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
            Container(
              width: listTileIconRadius,
              height: listTileIconRadius,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(listTileIconRadius / 8),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
              child: icon != null
                  ? PhosphorIcon(
                      icon!,
                      color: context.colors.buttonText,
                      size: listTileIconRadius / 2,
                    )
                  : emojiIcon != null
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        emojiIcon!,
                        style: context.textStyles.accountListTileEmoji.copyWith(
                          fontSize: listTileIconRadius / 2,
                          color: context.colors.buttonText,
                        ),
                        maxLines: 1,
                        softWrap: false,
                      ),
                    )
                  : null,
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
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),

                  ///
                  /// SUBTITLE
                  ///
                  Text(
                    subtitle,
                    style: context.textStyles.listTileSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),

            ///
            /// CHECKBOX
            ///
            AnimatedOpacity(
              opacity: isActive ? 1 : 0,
              duration: BokunSpizeDurations.animation,
              child: PhosphorIcon(
                PhosphorIconsBold.checkCircle,
                color: color,
                size: listTileIconRadius / 2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
