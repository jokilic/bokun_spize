import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/notification/announcement.dart';
import '../../../../models/notification/daily_summary.dart';
import '../../../../models/notification/support_reply.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/date_time.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/snackbars.dart';
import '../../../../util/spacing.dart';
import '../../../../util/tracking.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../../../../widgets/text_field_widget.dart';

/// Opens the full daily summary with the original summary date
Future<void> openDailySummarySheet(
  BuildContext context, {
  required DailySummary dailySummary,
  required ValueChanged<String>? onDeleted,
  required String body,
}) async {
  track(
    AnalyticsEvent.notificationViewed,
    parameters: {
      'type': 'daily_summary',
    },
  );
  await showBlurredModalBottomSheet(
    sheet: SheetName.viewNotification,
    context: context,
    builder: (sheetContext) => ViewNotificationSheet(
      title: 'notificationDailySummaryTitle'.tr(),
      bodyTitle: 'message'.tr(),
      body: body,
      date: dailySummary.dayBeingSummarized,
      sentAt: dailySummary.summaryAt,
      onDeletePressed: () => deleteDailySummary(
        context,
        dailySummary: dailySummary,
        onDeleted: onDeleted,
      ),
    ),
  );
}

/// Opens a saved support reply from notification history
Future<void> openSupportReplySheet(
  BuildContext context, {
  required SupportReply supportReply,
  required ValueChanged<String>? onDeleted,
}) async {
  track(
    AnalyticsEvent.notificationViewed,
    parameters: {
      'type': 'support_reply',
    },
  );
  await showBlurredModalBottomSheet(
    sheet: SheetName.viewNotification,
    context: context,
    builder: (_) => ViewNotificationSheet(
      title: 'notificationSupportReplyTitle'.tr(),
      bodyTitle: 'supportReplyText'.tr(),
      body: supportReply.text,
      originalMessage: supportReply.originalMessage,
      date: supportReply.sentAt,
      sentAt: supportReply.sentAt,
      onDeletePressed: () => deleteSupportReply(
        context,
        supportReply: supportReply,
        onDeleted: onDeleted,
      ),
    ),
  );
}

/// Opens a published announcement in the current app language
Future<void> openAnnouncementSheet(
  BuildContext context, {
  required Announcement announcement,
}) async {
  track(
    AnalyticsEvent.notificationViewed,
    parameters: {
      'type': 'announcement',
    },
  );
  final translation = announcement.forLanguage(
    context.locale.languageCode,
  );

  await showBlurredModalBottomSheet(
    sheet: SheetName.viewNotification,
    context: context,
    builder: (_) => ViewNotificationSheet(
      title: translation.title,
      bodyTitle: 'message'.tr(),
      body: translation.body,
      date: announcement.sentAt,
      sentAt: announcement.sentAt,
    ),
  );
}

/// Deletes [dailySummary] from Firebase
Future<void> deleteDailySummary(
  BuildContext context, {
  required DailySummary dailySummary,
  required ValueChanged<String>? onDeleted,
}) async {
  final success = await getIt.get<FirebaseService>().deleteDailySummary(
    dailySummary: dailySummary,
  );

  if (success) {
    track(
      AnalyticsEvent.notificationDeleted,
      parameters: {
        'type': 'daily_summary',
      },
    );
    onDeleted?.call(dailySummary.id);
  } else if (context.mounted) {
    showSnackbar(
      context,
      text: 'dailySummaryDeleteFailure'.tr(),
      icon: PhosphorIconsBold.warningOctagon,
    );
  }
}

/// Deletes [supportReply] from Firebase
Future<void> deleteSupportReply(
  BuildContext context, {
  required SupportReply supportReply,
  required ValueChanged<String>? onDeleted,
}) async {
  final success = await getIt.get<FirebaseService>().deleteSupportReply(
    supportReply: supportReply,
  );

  if (success) {
    track(
      AnalyticsEvent.notificationDeleted,
      parameters: {
        'type': 'support_reply',
      },
    );
    onDeleted?.call(supportReply.id);
  } else if (context.mounted) {
    showSnackbar(
      context,
      text: 'notificationSupportReplyDeleteFailure'.tr(),
      icon: PhosphorIconsBold.warningOctagon,
    );
  }
}

class ViewNotificationSheet extends StatefulWidget {
  final String title;
  final String bodyTitle;
  final String body;
  final String? originalMessage;
  final DateTime date;
  final DateTime sentAt;
  final Future<void> Function()? onDeletePressed;

  const ViewNotificationSheet({
    required this.title,
    required this.bodyTitle,
    required this.body,
    required this.date,
    required this.sentAt,
    this.onDeletePressed,
    this.originalMessage,
  });

  @override
  State<ViewNotificationSheet> createState() => ViewNotificationSheetState();
}

class ViewNotificationSheetState extends State<ViewNotificationSheet> {
  late final TextEditingController bodyController;
  late final TextEditingController? originalMessageController;

  @override
  void initState() {
    super.initState();

    bodyController = TextEditingController(
      text: widget.body,
    );

    final originalMessage = widget.originalMessage;
    originalMessageController = originalMessage == null
        ? null
        : TextEditingController(
            text: originalMessage,
          );
  }

  @override
  void dispose() {
    bodyController.dispose();
    originalMessageController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final date = getDateString(
      date: widget.date,
      dateFormat: 'dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );
    final time = getDateString(
      date: widget.sentAt,
      dateFormat: 'HH:mm',
      useTodayYesterdayTomorrow: false,
      languageCode: context.locale.languageCode,
    );

    final bodyAnimationStep = originalMessageController == null ? 3 : 4;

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
            /// TITLE & ACTIONS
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
                      /// DELETE BUTTON
                      ///
                      Opacity(
                        opacity: widget.onDeletePressed != null ? 1 : 0,
                        child: IgnorePointer(
                          ignoring: widget.onDeletePressed == null,
                          child: IconButton(
                            onPressed: () {
                              HapticFeedback.lightImpact();
                              widget.onDeletePressed!();
                              Navigator.of(context).pop();
                            },
                            icon: const PhosphorIcon(
                              PhosphorIconsBold.trash,
                              size: 22,
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              padding: const EdgeInsets.all(10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(100),
                              ),
                              backgroundColor: context.colors.delete,
                              foregroundColor: context.colors.buttonText,
                            ),
                          ),
                        ),
                      ),

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          widget.title,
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
            /// DATE & TIME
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
                  child: Text.rich(
                    TextSpan(
                      text: date,
                      children: [
                        WidgetSpan(
                          child: PhosphorIcon(
                            PhosphorIconsBold.dotOutline,
                            size: 16,
                            color: context.colors.text,
                          ),
                        ),
                        TextSpan(
                          text: time,
                        ),
                      ],
                    ),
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
            /// ORIGINAL MESSAGE
            ///
            if (originalMessageController != null) ...[
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: marginHorizontal,
                  vertical: 8,
                ),
                sliver: SliverToBoxAdapter(
                  child: Animate(
                    delay: BokunSpizeDurations.stateTransitionStagger * 3,
                    effects: const [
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
                    child: TextFieldWidget(
                      readOnly: true,
                      minLines: 3,
                      maxLines: null,
                      controller: originalMessageController!,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      title: 'accountContactSheetTextFieldTitle'.tr(),
                      textColor: context.colors.text,
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(
                child: SizedBox(height: 12),
              ),
            ],

            ///
            /// REPLY MESSAGE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * bodyAnimationStep,
                  effects: const [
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
                  child: TextFieldWidget(
                    readOnly: true,
                    minLines: 3,
                    maxLines: null,
                    controller: bodyController,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    title: widget.bodyTitle,
                    textColor: context.colors.text,
                  ),
                ),
              ),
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
