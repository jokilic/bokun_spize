import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/spacing.dart';

// TODO: Make this look like `AnnouncementAddSheet` (with comments and pretty much same code, we want to be consistent). Have titles and for the values just have 'readOnly' TextFields

class ViewAnnouncementSheet extends StatelessWidget {
  final Announcement announcement;
  final String date;
  final String time;

  const ViewAnnouncementSheet({
    required this.announcement,
    required this.date,
    required this.time,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(listTileRadius),
    child: ColoredBox(
      color: context.colors.scaffoldBackground,
      child: ListView(
        shrinkWrap: true,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          marginHorizontal,
          24,
          marginHorizontal,
          getBottomSpacing(context),
        ),
        children:
            [
                  Row(
                    children: [
                      const SizedBox(width: 42),
                      Expanded(
                        child: Text(
                          'announcementPreview'.tr(),
                          style: context.textStyles.sheetTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      IconButton(
                        onPressed: Navigator.of(context).pop,
                        icon: const PhosphorIcon(PhosphorIconsBold.x, size: 22),
                        style: IconButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.all(10),
                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                          foregroundColor: context.colors.text,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    '$date · $time',
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                  for (final (locale, language) in const [('en', 'English'), ('hr', 'Hrvatski')])
                    Padding(
                      padding: const EdgeInsets.only(top: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(language, style: context.textStyles.textFieldLabel),
                          const SizedBox(height: 8),
                          Text(
                            announcement.forLanguage(locale).title,
                            style: context.textStyles.listTileTitle,
                          ),
                          const SizedBox(height: 4),
                          SelectableText(
                            announcement.forLanguage(locale).body,
                            style: context.textStyles.listTileSubtitle,
                          ),
                        ],
                      ),
                    ),
                ]
                .animate(interval: BokunSpizeDurations.stateTransitionStagger)
                .fadeIn(duration: BokunSpizeDurations.animation, curve: Curves.easeOut)
                .moveY(begin: 10, end: 0, duration: BokunSpizeDurations.animation, curve: Curves.easeOutCubic),
      ),
    ),
  );
}
