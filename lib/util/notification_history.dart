import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../constants/constants.dart';
import '../models/notification/announcement.dart';
import '../models/notification/daily_summary.dart';
import '../models/notification/support_reply.dart';
import '../screens/account/announcements/announcement_detail_screen.dart';
import '../screens/account/sheets/view_notification/view_notification_sheet.dart';
import '../theme/extensions.dart';

/// Display data and tap action for a notification history tile
typedef NotificationHistoryEntry = ({
  ValueKey<String> key,
  String title,
  String body,
  int? bodyMaxLines,
  DateTime date,
  DateTime sentAt,
  IconData icon,
  Color color,
  Future<void> Function() onPressed,
});

/// Returns the latest history entries across announcements, daily summaries and support replies
List<NotificationHistoryEntry> buildNotificationHistoryEntries(
  BuildContext context, {
  required List<Announcement> announcements,
  required List<DailySummary> dailySummaries,
  required List<SupportReply> supportReplies,
  required String languageCode,
}) {
  final entries = <NotificationHistoryEntry>[];

  ///
  /// DAILY SUMMARIES
  ///
  for (final summary in dailySummaries) {
    final body = summary.notificationForLanguage(languageCode);

    entries.add(
      (
        key: ValueKey('dailySummary/${summary.id}'),
        title: 'notificationDailySummaryTitle'.tr(),
        body: body,
        bodyMaxLines: null,
        date: summary.dayBeingSummarized,
        sentAt: summary.summaryAt,
        icon: PhosphorIconsBold.chartLine,
        color: context.colors.protein,
        onPressed: () => openDailySummarySheet(
          context,
          dailySummary: summary,
          body: body,
        ),
      ),
    );
  }

  ///
  /// SUPPORT REPLIES
  ///
  for (final supportReply in supportReplies) {
    entries.add(
      (
        key: ValueKey('supportReply/${supportReply.id}'),
        title: 'notificationSupportReplyTitle'.tr(),
        body: supportReply.text,
        bodyMaxLines: 3,
        date: supportReply.sentAt,
        sentAt: supportReply.sentAt,
        icon: PhosphorIconsBold.envelopeSimple,
        color: context.colors.fat,
        onPressed: () => openSupportReplySheet(
          context,
          supportReply: supportReply,
        ),
      ),
    );
  }

  ///
  /// ANNOUNCEMENTS
  ///
  for (final announcement in announcements) {
    final copy = announcement.forLanguage(languageCode);

    entries.add(
      (
        key: ValueKey('announcement/${announcement.id}'),
        title: copy.title,
        body: copy.body,
        bodyMaxLines: 3,
        date: announcement.sentAt,
        sentAt: announcement.sentAt,
        icon: PhosphorIconsBold.megaphone,
        color: context.colors.account,
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AnnouncementDetailScreen(
                announcement: announcement,
              ),
            ),
          );
        },
      ),
    );
  }

  /// Sort all `entries`
  entries.sort(
    (first, second) => second.sentAt.compareTo(
      first.sentAt,
    ),
  );

  return entries.take(notificationHistoryLimit).toList();
}
