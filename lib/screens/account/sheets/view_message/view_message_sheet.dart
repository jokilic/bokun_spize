import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/contact_message/contact_message.dart';
import '../../../../models/notification/support_reply.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/date_time.dart';
import '../../../../util/email.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/text_field_widget.dart';
import 'widgets/view_message_list_tile.dart';

class ViewMessageSheet extends StatefulWidget {
  final ContactMessage message;
  final Function() onDeletePressed;
  final Future<ContactReply?> Function(String text) onReplyPressed;

  const ViewMessageSheet({
    required this.message,
    required this.onDeletePressed,
    required this.onReplyPressed,
  });

  @override
  State<ViewMessageSheet> createState() => ViewMessageSheetState();
}

class ViewMessageSheetState extends State<ViewMessageSheet> {
  late final TextEditingController messageController;
  late final TextEditingController replyController;

  ContactReply? reply;

  var isSendingReply = false;

  @override
  void initState() {
    super.initState();

    reply = widget.message.reply;

    messageController = TextEditingController(
      text: widget.message.message,
    );
    replyController = TextEditingController(
      text: reply?.text,
    );
  }

  @override
  void dispose() {
    messageController.dispose();
    replyController.dispose();
    super.dispose();
  }

  /// Sends one reply and displays the saved text and push result
  Future<void> sendReply() async {
    final text = replyController.text.trim();

    if (reply != null || isSendingReply || text.isEmpty) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();

    setState(
      () => isSendingReply = true,
    );

    final savedReply = await widget.onReplyPressed(text);

    if (mounted) {
      if (savedReply != null) {
        replyController.text = savedReply.text;
      }

      setState(() {
        reply = savedReply;
        isSendingReply = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isReplySent = reply != null;
    final draft = replyController.text.trim();

    final date = getDateString(
      date: message.createdAt,
      dateFormat: 'dd MMM',
      languageCode: context.locale.languageCode,
      includeYearIfNotCurrentYear: true,
    );

    final time = getDateString(
      date: message.createdAt,
      dateFormat: 'HH:mm',
      useTodayYesterdayTomorrow: false,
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
                      /// DELETE BUTTON
                      ///
                      IconButton(
                        onPressed: isSendingReply
                            ? null
                            : () {
                                widget.onDeletePressed();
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

                      ///
                      /// TITLE
                      ///
                      Expanded(
                        child: Text(
                          'message'.tr(),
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
            /// TEXT
            ///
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
                    maxLines: 3,
                    controller: messageController,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    title: 'message'.tr(),
                    textColor: context.colors.text,
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 4),
            ),

            ///
            /// EMAIL
            ///
            ViewMessageListTile(
              animationDelay: BokunSpizeDurations.stateTransitionStagger * 4,
              onPressed: () {
                HapticFeedback.lightImpact();
                openEmail(
                  message.userEmail,
                );
              },
              icon: PhosphorIconsBold.at,
              iconBackgroundColor: context.colors.protein,
              title: message.userEmail,
              subtitle: 'emailAddress'.tr(),
            ),

            ///
            /// PLATFORM
            ///
            ViewMessageListTile(
              animationDelay: BokunSpizeDurations.stateTransitionStagger * 5,
              onPressed: () {},
              icon: PhosphorIconsBold.deviceMobileCamera,
              iconBackgroundColor: context.colors.carbs,
              title: message.platform,
              subtitle: 'platform'.tr(),
            ),

            ///
            /// APP VERSION
            ///
            ViewMessageListTile(
              animationDelay: BokunSpizeDurations.stateTransitionStagger * 6,
              onPressed: () {},
              icon: PhosphorIconsBold.gitBranch,
              iconBackgroundColor: context.colors.fat,
              title: 'v${message.appVersion}',
              subtitle: 'appVersion'.tr(),
            ),

            ///
            /// ADMIN REPLY TEXT FIELD
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 7,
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
                    readOnly: isReplySent || isSendingReply,
                    minLines: 3,
                    maxLines: 3,
                    controller: replyController,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.newline,
                    title: 'supportReplyText'.tr(),
                    hintText: 'supportReplyHint'.tr(),
                    textColor: context.colors.text,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 20),
            ),

            ///
            /// ADMIN REPLY BUTTON
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 8,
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
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: isReplySent || isSendingReply || draft.isEmpty ? null : sendReply,
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        shape: const StadiumBorder(),
                        textStyle: context.textStyles.mainButton,
                        padding: const EdgeInsets.all(20),
                        backgroundColor: context.colors.protein,
                        foregroundColor: context.colors.buttonText,
                        disabledBackgroundColor: context.colors.protein.withValues(alpha: 0.25),
                        disabledForegroundColor: context.colors.buttonText.withValues(alpha: 0.75),
                      ),
                      child: Text(
                        (isReplySent
                                ? 'supportReplySent'
                                : isSendingReply
                                ? 'supportReplySending'
                                : 'supportReplySend')
                            .tr(),
                        textAlign: TextAlign.center,
                      ),
                    ),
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
