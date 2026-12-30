import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../../constants/constants.dart';
import '../../../../../constants/durations.dart';
import '../../../../../models/notification/notification_settings.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'notifications_permission_tile.dart';
import 'notifications_sheet_list_tile.dart';
import 'notifications_time_button.dart';

enum NotificationRow {
  permission,
  weighReminder,
  dailySummary,
  announcements,
}

class NotificationsSuccess extends StatelessWidget {
  final bool showSummary;
  final NotificationSettings settings;
  final bool isUpdatingPermission;
  final bool permissionGranted;
  final String permissionStatusText;
  final String weighReminderTime;
  final String dailySummaryTime;
  final Function() handlePermissionStatusPressed;
  final Function(
    BuildContext context, {
    required NotificationSettings newSettings,
  })
  handleSettingsPressed;
  final Function(BuildContext context) updateWeighReminderTimeViaPicker;
  final Function(BuildContext context) updateDailySummaryTimeViaPicker;

  const NotificationsSuccess({
    required this.showSummary,
    required this.settings,
    required this.isUpdatingPermission,
    required this.permissionGranted,
    required this.permissionStatusText,
    required this.dailySummaryTime,
    required this.weighReminderTime,
    required this.handlePermissionStatusPressed,
    required this.handleSettingsPressed,
    required this.updateWeighReminderTimeViaPicker,
    required this.updateDailySummaryTimeViaPicker,
  });

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final row in NotificationRow.values)
        if (showSummary || row != NotificationRow.dailySummary) row,
    ];
    return buildRows(rows);
  }

  /// Preserve saved preferences when summary scheduling is unavailable
  Widget buildRows(List<NotificationRow> rows) => BokunSpizeAnimatedSliverList(
    itemCount: rows.length,
    staggerOffset: 3,
    effectsBuilder: (index) => index == 0
        ? BokunSpizeAnimatedSliverList.shortSlideEffects
        : const [
            FadeEffect(
              duration: BokunSpizeDurations.animation,
              curve: Curves.easeOut,
            ),
            MoveEffect(
              begin: Offset(0, 18),
              end: Offset.zero,
              duration: BokunSpizeDurations.animation,
              curve: Curves.easeOutCubic,
            ),
            ScaleEffect(
              begin: Offset(0.98, 0.98),
              end: Offset(1, 1),
              alignment: Alignment.topCenter,
              duration: BokunSpizeDurations.animation,
              curve: Curves.easeOutCubic,
            ),
          ],
    itemBuilder: (context, index) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: marginHorizontal,
        vertical: 8,
      ),
      child: switch (rows[index]) {
        NotificationRow.permission => NotificationsPermissionTile(
          permissionGranted: permissionGranted,
          permissionStatusText: permissionStatusText,
          onPressed: isUpdatingPermission ? null : handlePermissionStatusPressed,
        ),

        ///
        /// RECORD YOUR WEIGHT
        ///
        NotificationRow.weighReminder => NotificationsSheetListTile(
          onPressed: () => handleSettingsPressed(
            context,
            newSettings: settings.copyWith(
              weighReminderEnabled: !settings.weighReminderEnabled,
            ),
          ),
          isActive: settings.weighReminderEnabled,
          color: context.colors.carbs,
          icon: PhosphorIconsBold.personSimple,
          title: 'notificationsWeighReminderTitle'.tr(),
          subtitle: 'notificationsWeighReminderSubtitle'.tr(),
          belowTextWidget: settings.weighReminderEnabled
              ? Container(
                  padding: const EdgeInsets.only(
                    top: 6,
                    left: 76,
                  ),
                  alignment: Alignment.centerLeft,
                  child: NotificationsTimeButton(
                    time: weighReminderTime,
                    onPressed: () => updateWeighReminderTimeViaPicker(context),
                  ),
                )
              : null,
        ),

        ///
        /// REVIEW PREVIOUS DAY
        ///
        NotificationRow.dailySummary => NotificationsSheetListTile(
          onPressed: () => handleSettingsPressed(
            context,
            newSettings: settings.copyWith(
              dailySummaryEnabled: !settings.dailySummaryEnabled,
            ),
          ),
          isActive: settings.dailySummaryEnabled,
          color: context.colors.protein,
          icon: PhosphorIconsBold.chartLine,
          title: 'notificationsDailySummaryTitle'.tr(),
          subtitle: 'notificationsDailySummarySubtitle'.tr(),
          belowTextWidget: settings.dailySummaryEnabled
              ? Padding(
                  padding: const EdgeInsets.only(
                    top: 8,
                    left: 76,
                  ),
                  child: NotificationsTimeButton(
                    time: dailySummaryTime,
                    onPressed: () => updateDailySummaryTimeViaPicker(context),
                  ),
                )
              : null,
        ),

        ///
        /// ANNOUNCEMENTS
        ///
        NotificationRow.announcements => NotificationsSheetListTile(
          onPressed: () => handleSettingsPressed(
            context,
            newSettings: settings.copyWith(
              announcementsEnabled: !settings.announcementsEnabled,
            ),
          ),
          isActive: settings.announcementsEnabled,
          color: context.colors.fat,
          icon: PhosphorIconsBold.megaphone,
          title: 'accountAnnouncementsTitle'.tr(),
          subtitle: 'accountAnnouncementsSubtitle'.tr(),
        ),
      },
    ),
  );
}
