import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/notification_history.dart';
import '../notification_history/notification_history_sheet.dart';
import '../notification_history/widgets/notification_history_empty.dart';

class AnnouncementsSheet extends WatchingWidget {
  /// Shows the latest announcements to admins
  @override
  Widget build(BuildContext context) {
    final isAdmin = watchFuture<FirebaseService, bool?>(
      (firebase) async => (await firebase.getUserMetrics())?.isAdmin == true,
      initialValue: null,
    );
    final announcements = watchFuture<FirebaseService, List<Announcement>?>(
      (firebase) => firebase.getAnnouncements(),
      initialValue: null,
    );

    final entries = buildNotificationHistoryEntries(
      context,
      announcements: isAdmin.data == true ? announcements.data ?? const [] : const [],
      dailySummaries: const [],
      supportReplies: const [],
      languageCode: context.locale.languageCode,
    );

    return NotificationHistoryView(
      entries: entries,
      title: 'notificationsAnnouncementsTitle'.tr(),
      subtitle: 'notificationsAnnouncementsSubtitle'.tr(),
      leading: IconButton(
        tooltip: 'announcementNew'.tr(),
        // TODO: Open the new announcement sheet when available
        onPressed: null,
        icon: const PhosphorIcon(PhosphorIconsBold.plus, size: 22),
        style: IconButton.styleFrom(
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.all(10),
          shape: const CircleBorder(),
          disabledBackgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
          disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
        ),
      ),
      emptyState: buildEmptyState(isAdmin, announcements),
    );
  }

  /// Distinguishes loading and access failures from an empty archive
  Widget buildEmptyState(AsyncSnapshot<bool?> isAdmin, AsyncSnapshot<List<Announcement>?> announcements) {
    if (isAdmin.hasError || announcements.hasError) {
      return buildStatus(Text('announcementLoadFailure'.tr()));
    }
    if (isAdmin.data == false) {
      return buildStatus(Text('announcementAdminRequired'.tr()));
    }
    if (!isAdmin.hasData || !announcements.hasData) {
      return buildStatus(const CircularProgressIndicator());
    }

    return NotificationHistoryEmpty(
      animationDelay: BokunSpizeDurations.stateTransitionStagger * 3,
      title: 'announcementEmpty'.tr(),
      icon: PhosphorIconsBold.megaphone,
    );
  }

  /// Centers the current status below the sheet header
  Widget buildStatus(Widget child) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.all(marginHorizontal),
      child: Center(child: child),
    ),
  );
}
