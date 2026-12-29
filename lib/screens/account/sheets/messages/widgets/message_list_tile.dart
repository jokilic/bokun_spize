import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../constants/constants.dart';
import '../../../../../models/contact_message/contact_message.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../util/date_time.dart';
import '../../../../../util/haptics.dart';

class MessageListTile extends StatelessWidget {
  final Function() onPressed;
  final ContactMessage message;
  final bool isNotReplied;

  const MessageListTile({
    required this.onPressed,
    required this.message,
    required this.isNotReplied,
  });

  @override
  Widget build(BuildContext context) {
    final date = getDateString(
      date: message.createdAt,
      dateFormat: 'dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    final time = getDateString(
      date: message.createdAt,
      dateFormat: 'HH:mm',
      useTodayYesterdayTomorrow: false,
      languageCode: context.locale.languageCode,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: marginHorizontal,
        vertical: 8,
      ),
      child: Material(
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
                    padding: const EdgeInsets.all(listTileIconRadius / 4),
                    color: context.colors.carbs,
                    child: PhosphorIcon(
                      PhosphorIconsBold.chatCircleText,
                      color: context.colors.buttonText,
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
                        message.userEmail,
                        style: context.textStyles.listTileTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),

                      ///
                      /// SUBTITLE
                      ///
                      Text.rich(
                        TextSpan(
                          text: date,
                          children: [
                            WidgetSpan(
                              child: PhosphorIcon(
                                PhosphorIconsBold.dotOutline,
                                size: 14,
                                color: context.colors.text.withValues(alpha: 0.7),
                              ),
                            ),
                            TextSpan(
                              text: time,
                            ),
                          ],
                        ),
                        style: context.textStyles.listTileSubtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),

                ///
                /// UNREAD ICON
                ///
                Opacity(
                  opacity: isNotReplied ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !isNotReplied,
                    child: IconButton(
                      onPressed: withLightImpact,
                      icon: const PhosphorIcon(
                        PhosphorIconsBold.envelopeSimple,
                        size: 22,
                      ),
                      style: IconButton.styleFrom(
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.all(10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(100),
                        ),
                        backgroundColor: context.colors.scaffoldBackground,
                        foregroundColor: context.colors.delete,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
