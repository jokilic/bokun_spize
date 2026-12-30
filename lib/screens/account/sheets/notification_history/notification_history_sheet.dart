import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../models/notification/daily_summary.dart';
import '../../../../models/notification/support_reply.dart';
import '../../../../services/firebase_service.dart';
import '../../../../services/remote_config_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/haptics.dart';
import '../../../../util/notifications.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/animated_sheet_scroll_view.dart';
import 'widgets/notification_history_empty.dart';
import 'widgets/notification_history_error.dart';
import 'widgets/notification_history_loading.dart';
import 'widgets/notification_history_success.dart';

class NotificationHistorySheet extends WatchingStatefulWidget {
  @override
  State<NotificationHistorySheet> createState() => NotificationHistorySheetState();
}

class NotificationHistorySheetState extends State<NotificationHistorySheet> {
  final deletedSummaryIds = <String>{};
  final deletedReplyIds = <String>{};

  /// Hides a successfully deleted entry without fetching history again
  void removeEntry({
    required String removeId,
    required Set<String> deletedIds,
  }) {
    if (mounted) {
      setState(
        () => deletedIds.add(removeId),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dailySummaries = watchFuture<FirebaseService, List<DailySummary>>(
      (firebase) => firebase.getDailySummaries(),
      initialValue: const [],
    );
    final supportReplies = watchFuture<FirebaseService, List<SupportReply>>(
      (firebase) => firebase.getSupportReplies(),
      initialValue: const [],
    );
    final announcements = watchFuture<FirebaseService, List<Announcement>>(
      (firebase) => firebase.getAnnouncements(),
      initialValue: const [],
    );

    final latestEntriesLimit = watchPropertyValue<RemoteConfigService, int>(
      (service) => service.value.latestEntriesLimit,
    );

    final entries = buildNotificationEntries(
      context,
      latestEntriesLimit: latestEntriesLimit,
      announcements: announcements.data ?? const [],
      dailySummaries:
          dailySummaries.data
              ?.where(
                (summary) => !deletedSummaryIds.contains(
                  summary.id,
                ),
              )
              .toList() ??
          const [],
      supportReplies:
          supportReplies.data
              ?.where(
                (reply) => !deletedReplyIds.contains(
                  reply.id,
                ),
              )
              .toList() ??
          const [],
      onSummaryDeleted: (removeId) => removeEntry(
        removeId: removeId,
        deletedIds: deletedSummaryIds,
      ),
      onReplyDeleted: (removeId) => removeEntry(
        removeId: removeId,
        deletedIds: deletedReplyIds,
      ),
      languageCode: context.locale.languageCode,
    );

    final sources = [
      dailySummaries,
      supportReplies,
      announcements,
    ];

    final loading = sources.any(
      (source) => source.connectionState == ConnectionState.waiting,
    );
    final failed = sources.any(
      (source) => source.hasError,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: AnimatedSheetScrollView(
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
                      /// PLACEHOLDER BUTTON
                      ///
                      Opacity(
                        opacity: 0,
                        child: IgnorePointer(
                          child: IconButton(
                            onPressed: null,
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
                        ),
                      ),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'notificationHistoryTitle'.tr(),
                          style: context.textStyles.sheetTitle,
                          textAlign: TextAlign.center,
                        ),
                      ),

                      ///
                      /// CLOSE BUTTON
                      ///
                      IconButton(
                        onPressed: () => withLightImpact(Navigator.of(context).pop),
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
                    'notificationHistorySheetSubtitle'.tr(),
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
            /// NOTIFICATIONS
            ///
            if (entries.isNotEmpty)
              NotificationHistorySuccess(
                entries: entries,
              )
            else if (loading)
              NotificationHistoryLoading()
            else if (failed)
              NotificationHistoryError()
            else
              NotificationHistoryEmpty(),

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
