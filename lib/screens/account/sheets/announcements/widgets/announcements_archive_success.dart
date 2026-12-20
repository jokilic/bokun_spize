import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../util/date_time.dart';
import '../../../../../util/notification_history.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'announcements_archive_list_tile.dart';

class AnnouncementsArchiveSuccess extends StatelessWidget {
  final List<NotificationHistoryEntry> entries;

  const AnnouncementsArchiveSuccess({
    required this.entries,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: entries.length,
    itemKey: (index) => entries[index].key,
    staggerOffset: 3,
    findChildIndexCallback: (key) {
      final index = entries.indexWhere(
        (entry) => entry.key == key,
      );
      return index == -1 ? null : index;
    },
    itemBuilder: (context, index) {
      final entry = entries[index];

      final date = getDateString(
        date: entry.date,
        dateFormat: 'dd MMM',
        languageCode: context.locale.languageCode,
        includeYearIfNotCurrentYear: true,
      );

      final time = getDateString(
        date: entry.sentAt,
        dateFormat: 'HH:mm',
        useTodayYesterdayTomorrow: false,
        languageCode: context.locale.languageCode,
        lowercaseTodayYesterdayTomorrow: true,
      );

      return AnnouncementsArchiveListTile(
        onPressed: () {
          HapticFeedback.lightImpact();
          entry.onPressed();
        },
        color: entry.color,
        icon: entry.icon,
        title: entry.title,
        body: entry.body,
        bodyMaxLines: entry.bodyMaxLines,
        date: date,
        time: time,
      );
    },
  );
}
