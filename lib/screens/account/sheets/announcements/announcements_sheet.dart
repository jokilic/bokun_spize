import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/notification_history.dart';
import '../../../../util/spacing.dart';
import 'widgets/announcements_archive_success.dart';
import 'widgets/announcements_empty.dart';
import 'widgets/announcements_error.dart';
import 'widgets/announcements_loading.dart';

class AnnouncementsSheet extends WatchingWidget {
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

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(
              child: SizedBox(height: 24),
            ),

            ///
            /// TITLE & CLOSE BUTTON
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 10),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ///
                      /// LEADING ACTION
                      ///
                      IconButton(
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

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'notificationsAnnouncementsTitle'.tr(),
                          style: context.textStyles.sheetTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ///
                      /// CLOSE BUTTON
                      ///
                      IconButton(
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        onPressed: Navigator.of(context).pop,
                        icon: const PhosphorIcon(
                          PhosphorIconsBold.x,
                          size: 22,
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.all(10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(100),
                          ),
                          backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                          foregroundColor: context.colors.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            ///
            /// SUBTITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 2,
                  effects: const [
                    FadeEffect(
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOut,
                    ),
                    MoveEffect(
                      begin: Offset(0, 8),
                      end: Offset.zero,
                      duration: BokunSpizeDurations.animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ],
                  child: Text(
                    'notificationsAnnouncementsSubtitle'.tr(),
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
            ),

            ///
            /// ANNOUNCEMENTS
            ///
            if (isAdmin.hasError || announcements.hasError)
              const AnnouncementsError()
            else if (isAdmin.data == false)
              const AnnouncementsError(
                adminRequired: true,
              )
            else if (!isAdmin.hasData || !announcements.hasData)
              AnnouncementsLoading()
            else if (entries.isEmpty)
              AnnouncementsEmpty()
            else
              AnnouncementsArchiveSuccess(
                entries: entries,
              ),

            ///
            /// BOTTOM SPACING
            ///
            SliverToBoxAdapter(
              child: SizedBox(
                height: getBottomSpacing(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
