import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/constants.dart';
import '../../../models/notification/announcement.dart';
import '../../../theme/extensions.dart';
import '../../../util/date_time.dart';

// TODO: Work on this

class AnnouncementDetailScreen extends StatelessWidget {
  final Announcement announcement;

  const AnnouncementDetailScreen({
    required this.announcement,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.languageCode;
    final copy = announcement.forLanguage(locale);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'notificationsAnnouncementsTitle'.tr(),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(marginHorizontal),
          children: [
            Text(
              copy.title,
              style: context.textStyles.sheetTitle,
            ),
            const SizedBox(height: 8),
            Text(
              getDateString(
                date: announcement.sentAt,
                dateFormat: 'dd MMM yyyy, HH:mm',
                useTodayYesterdayTomorrow: false,
                languageCode: locale,
              ),
              style: context.textStyles.sheetSubtitle,
            ),
            const SizedBox(height: 24),
            SelectableText(
              copy.body,
            ),
          ],
        ),
      ),
    );
  }
}
