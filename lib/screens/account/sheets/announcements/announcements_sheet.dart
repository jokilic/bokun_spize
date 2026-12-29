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
import '../../../../util/snackbars.dart';
import '../../../../util/spacing.dart';
import '../../../../util/typedefs.dart';
import '../../../../widgets/animated_sheet_scroll_view.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../announcement_add/announcement_add_sheet.dart';
import '../view_announcement/view_announcement_sheet.dart';
import 'widgets/announcements_empty.dart';
import 'widgets/announcements_error.dart';
import 'widgets/announcements_loading.dart';
import 'widgets/announcements_success.dart';

class AnnouncementsSheet extends WatchingWidget {
  /// Deletes the selected announcement and reports failures on the list sheet
  Future<void> deleteAnnouncement(
    BuildContext context, {
    required Announcement announcement,
  }) async {
    final success = await getIt.get<FirebaseService>().deleteAnnouncement(
      announcement: announcement,
    );

    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: 'announcementDeleteFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Opens the announcement editor and returns a completed submission
  Future<void> openAnnouncementAddSheet(BuildContext context) async {
    unawaited(
      HapticFeedback.lightImpact(),
    );

    /// Open `AnnouncementAddSheet`
    final submission = await showBlurredModalBottomSheet<AnnouncementSubmission>(
      sheet: SheetName.announcementAdd,
      context: context,
      builder: (context) => AnnouncementAddSheet(),
    );

    /// Submission exists, remove `AnnouncementsSheet` & continue logic
    if (submission != null && context.mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop<AnnouncementSubmission>(submission);
    }
  }

  @override
  Widget build(BuildContext context) {
    final announcements = watchStream<FirebaseService, List<Announcement>>(
      (firebase) => firebase.listenToAnnouncements(),
      initialValue: const [],
    );

    final items = announcements.data ?? const <Announcement>[];

    final loading = announcements.connectionState == ConnectionState.waiting;
    final failed = announcements.hasError;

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
                      /// ADD BUTTON
                      ///
                      IconButton(
                        onPressed: () => openAnnouncementAddSheet(context),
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
                          'accountAnnouncementsTitle'.tr(),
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
                    'accountAnnouncementsSubtitle'.tr(),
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
            if (items.isNotEmpty)
              AnnouncementsSuccess(
                announcements: items,
                onAnnouncementPressed: ({required announcement, required date, required time}) {
                  HapticFeedback.lightImpact();
                  showBlurredModalBottomSheet(
                    sheet: SheetName.viewAnnouncement,
                    context: context,
                    builder: (sheetContext) => ViewAnnouncementSheet(
                      announcement: announcement,
                      date: date,
                      time: time,
                      onDeletePressed: () {
                        HapticFeedback.lightImpact();
                        deleteAnnouncement(
                          context,
                          announcement: announcement,
                        );
                      },
                    ),
                  );
                },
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
