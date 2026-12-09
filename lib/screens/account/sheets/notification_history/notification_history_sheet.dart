import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/daily_summary.dart';
import '../../../../models/notification/support_reply.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/date_time.dart';
import '../../../../util/spacing.dart';
import 'notification_history_empty.dart';
import 'notification_history_list_tile.dart';
import 'view_notification_history_sheet.dart';

class NotificationHistorySheet extends WatchingStatefulWidget {
  @override
  State<NotificationHistorySheet> createState() => NotificationHistorySheetState();
}

class NotificationHistorySheetState extends State<NotificationHistorySheet> {
  @override
  Widget build(BuildContext context) {
    final dailySummaries = watchStream<FirebaseService, List<DailySummary>>(
      (firebaseService) => firebaseService.listenToDailySummaries(),
      initialValue: const <DailySummary>[],
    ).requireData;
    final supportReplies = watchStream<FirebaseService, List<SupportReply>>(
      (firebaseService) => firebaseService.listenToSupportReplies(),
      initialValue: const <SupportReply>[],
    ).requireData;

    final languageCode = context.locale.languageCode;

    // TODO: This looks so chaotic, what is going on here?
    final entries =
        [
          ...dailySummaries.map((summary) {
            final title = 'notificationHistoryListTileTitle'.tr(
              args: [
                getDateString(
                  date: summary.dayBeingSummarized,
                  dateFormat: 'dd MMM',
                  languageCode: languageCode,
                  includeYearIfNotCurrentYear: true,
                  lowercaseTodayYesterdayTomorrow: true,
                ),
              ],
            );
            final body = summary.notificationForLanguage(languageCode);
            return (
              key: ValueKey('dailySummary/${summary.id}'),
              title: title,
              body: body,
              bodyMaxLines: null,
              date: summary.dayBeingSummarized,
              sentAt: summary.summaryAt,
              icon: PhosphorIconsBold.chartLine,
              color: context.colors.protein,
              onPressed: () => openDailySummarySheet(context, dailySummary: summary, title: title, body: body),
            );
          }),

          for (final supportReply in supportReplies)
            (
              key: ValueKey('supportReply/${supportReply.id}'),
              title: 'notificationSupportReplyTitle'.tr(),
              body: supportReply.text,
              bodyMaxLines: 3,
              date: supportReply.sentAt,
              sentAt: supportReply.sentAt,
              icon: PhosphorIconsBold.envelope,
              color: context.colors.account,
              onPressed: () => openSupportReplySheet(
                context,
                supportReply: supportReply,
              ),
            ),
        ]..sort(
          (first, second) => second.sentAt.compareTo(
            first.sentAt,
          ),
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
              SliverList.builder(
                itemCount: entries.length,
                findChildIndexCallback: (key) {
                  final index = entries.indexWhere(
                    (entry) => entry.key == key,
                  );
                  return index == -1 ? null : index;
                },
                itemBuilder: (context, index) {
                  final entry = entries[index];

                  final listTile = NotificationHistoryListTile(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      entry.onPressed();
                    },
                    color: entry.color,
                    icon: entry.icon,
                    title: entry.title,
                    body: entry.body,
                    bodyMaxLines: entry.bodyMaxLines,
                    date: getDateString(
                      date: entry.date,
                      dateFormat: 'dd MMM',
                      languageCode: languageCode,
                      includeYearIfNotCurrentYear: true,
                    ),
                    time: getDateString(
                      date: entry.sentAt,
                      dateFormat: 'HH:mm',
                      useTodayYesterdayTomorrow: false,
                      languageCode: languageCode,
                      lowercaseTodayYesterdayTomorrow: true,
                    ),
                  );

                  if (index >= 6) {
                    return KeyedSubtree(
                      key: entry.key,
                      child: listTile,
                    );
                  }

                  return Animate(
                    key: entry.key,
                    delay: BokunSpizeDurations.stateTransitionStagger * (3 + index),
                    effects: const [
                      FadeEffect(
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOut,
                      ),
                      MoveEffect(
                        begin: Offset(0, 18),
                        end: Offset.zero,
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOutCubic,
                      ),
                      ScaleEffect(
                        begin: Offset(0.98, 0.98),
                        end: Offset(1, 1),
                        alignment: Alignment.topCenter,
                        duration: BokunSpizeDurations.stateTransition,
                        curve: Curves.easeOutCubic,
                      ),
                    ],
                    child: listTile,
                  );
                },
              ),

            ///
            /// EMPTY
            ///
            if (entries.isEmpty)
              NotificationHistoryEmpty(
                animationDelay: BokunSpizeDurations.stateTransitionStagger * 3,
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
