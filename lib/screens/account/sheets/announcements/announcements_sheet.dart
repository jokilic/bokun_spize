import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/notification_history.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../announcement_add/announcement_add_sheet.dart';
import 'announcements_controller.dart';
import 'widgets/announcements_empty.dart';
import 'widgets/announcements_error.dart';
import 'widgets/announcements_loading.dart';
import 'widgets/announcements_success.dart';

class AnnouncementsSheet extends WatchingStatefulWidget {
  @override
  State<AnnouncementsSheet> createState() => AnnouncementsSheetState();
}

class AnnouncementsSheetState extends State<AnnouncementsSheet> {
  @override
  void initState() {
    super.initState();

    registerIfNotInitialized<AnnouncementsController>(
      () => AnnouncementsController(
        firebase: getIt.get<FirebaseService>(),
      ),
    );
  }

  @override
  void dispose() {
    unRegisterIfNotDisposed<AnnouncementsController>();
    super.dispose();
  }

  /// Keeps pending submissions available if the composer is dismissed during publication
  void openAnnouncementAddSheet() {
    HapticFeedback.lightImpact();

    showBlurredModalBottomSheet(
      context: context,
      builder: (context) => AnnouncementAddSheet(
        controller: getIt.get<AnnouncementsController>(),
      ),
    );
  }

  /// Watches the latest announcements and refreshes the list after publication
  @override
  Widget build(BuildContext context) {
    final announcements = watchFuture<AnnouncementsController, List<Announcement>>(
      (controller) => controller.announcements,
      target: watchIt<AnnouncementsController>(),
      initialValue: const [],
      allowFutureChange: true,
    );

    final entries = buildNotificationEntries(
      context,
      announcements: announcements.data ?? const [],
      dailySummaries: const [],
      supportReplies: const [],
      languageCode: context.locale.languageCode,
    );

    final loading = announcements.connectionState == ConnectionState.waiting;
    final failed = announcements.hasError;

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
                      /// ADD BUTTON
                      ///
                      IconButton(
                        onPressed: openAnnouncementAddSheet,
                        icon: const PhosphorIcon(
                          PhosphorIconsBold.plus,
                          size: 22,
                        ),
                        style: IconButton.styleFrom(
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: const EdgeInsets.all(10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(100),
                          ),
                          backgroundColor: context.colors.listTileBackground.withValues(
                            alpha: 0.5,
                          ),
                          foregroundColor: context.colors.text,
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
            if (entries.isNotEmpty)
              AnnouncementsSuccess(
                entries: entries,
              )
            else if (loading)
              AnnouncementsLoading()
            else if (failed)
              AnnouncementsError()
            else
              AnnouncementsEmpty(),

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
