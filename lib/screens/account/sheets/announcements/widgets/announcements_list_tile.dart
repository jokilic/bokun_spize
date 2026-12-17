import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../models/notification/announcement.dart';
import '../announcements_controller.dart' show announcementLanguageLabels;

class AnnouncementsListTile extends StatelessWidget {
  final Announcement announcement;
  final VoidCallback onPressed;
  final VoidCallback? onRetry;

  const AnnouncementsListTile({
    required this.announcement,
    required this.onPressed,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final title = announcement.forLanguage(context.locale.languageCode).title;
    final canRetry = announcement.pushStatus.containsValue(AnnouncementPushStatus.failed);

    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in announcementLanguageLabels.entries)
            Text(
              'announcementLanguageStatus'.tr(
                args: [
                  entry.value,
                  'announcementPush_${announcement.pushStatus[entry.key]!.name}'.tr(),
                ],
              ),
            ),
        ],
      ),
      trailing: canRetry
          ? TextButton(
              onPressed: onRetry,
              child: Text('announcementRetry'.tr()),
            )
          : null,
      onTap: onPressed,
    );
  }
}
