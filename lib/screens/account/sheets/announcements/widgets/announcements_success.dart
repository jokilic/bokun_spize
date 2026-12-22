import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../models/notification/announcement.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../util/date_time.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'announcements_list_tile.dart';

class AnnouncementsSuccess extends StatelessWidget {
  final List<Announcement> announcements;
  final Function({
    required Announcement announcement,
    required String date,
    required String time,
  })
  onAnnouncementPressed;

  const AnnouncementsSuccess({
    required this.announcements,
    required this.onAnnouncementPressed,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: announcements.length,
    itemKey: (index) => ValueKey(
      announcements[index].id,
    ),
    staggerOffset: 3,
    findChildIndexCallback: (key) {
      final index = announcements.indexWhere(
        (announcement) => ValueKey(announcement.id) == key,
      );
      return index == -1 ? null : index;
    },
    itemBuilder: (context, index) {
      final announcement = announcements[index];
      final translation = announcement.forLanguage(
        context.locale.languageCode,
      );

      final date = getDateString(
        date: announcement.sentAt,
        dateFormat: 'dd MMM',
        languageCode: context.locale.languageCode,
        includeYearIfNotCurrentYear: true,
      );

      final time = getDateString(
        date: announcement.sentAt,
        dateFormat: 'HH:mm',
        useTodayYesterdayTomorrow: false,
        languageCode: context.locale.languageCode,
        lowercaseTodayYesterdayTomorrow: true,
      );

      return AnnouncementsListTile(
        onPressed: () => onAnnouncementPressed(
          announcement: announcement,
          date: date,
          time: time,
        ),
        icon: PhosphorIconsBold.megaphone,
        title: translation.title,
        body: translation.body,
        date: date,
        time: time,
        color: context.colors.account,
        bodyMaxLines: 3,
      );
    },
  );
}
