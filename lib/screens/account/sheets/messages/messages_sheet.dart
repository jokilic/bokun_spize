import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/contact_message/contact_message.dart';
import '../../../../services/firebase_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/snackbars.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../view_message/view_message_sheet.dart';
import 'widgets/message_list_tile.dart';
import 'widgets/messages_empty.dart';

class MessagesSheet extends WatchingStatefulWidget {
  @override
  State<MessagesSheet> createState() => _MessagesSheetState();
}

class _MessagesSheetState extends State<MessagesSheet> {
  /// Deletes [message] from Firebase
  Future<void> deleteContactMessage(
    BuildContext context, {
    required ContactMessage message,
  }) async {
    final success = await getIt.get<FirebaseService>().deleteContactMessage(
      contactMessage: message,
    );

    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: 'messageDeleteFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Sends a support reply and shows the result from the messages sheet
  Future<void> sendSupportReply({
    required String messageId,
    required String text,
  }) async {
    final reply = await getIt.get<FirebaseService>().replyToContactMessage(
      messageId: messageId,
      text: text,
    );

    if (!mounted) {
      return;
    }

    final success = reply != null;
    showSnackbar(
      context,
      text: success ? 'supportReplySent'.tr() : 'supportReplySendFailure'.tr(),
      icon: success ? PhosphorIconsBold.checkCircle : PhosphorIconsBold.warningOctagon,
    );
  }

  /// Opens [ViewMessageSheet]
  Future<void> openViewMessageSheet(
    BuildContext context, {
    required ContactMessage message,
  }) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (sheetContext) => ViewMessageSheet(
      message: message,
      onReplyPressed: (text) => sendSupportReply(
        messageId: message.id,
        text: text,
      ),
      onDeletePressed: () {
        HapticFeedback.lightImpact();
        deleteContactMessage(
          context,
          message: message,
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    /// Listens to any changes in `contactMessages` from [Firebase]
    final contactMessages =
        watchStream<FirebaseService, List<ContactMessage>>(
          (firebaseService) => firebaseService.listenToContactMessages(),
          initialValue: const <ContactMessage>[],
        ).data ??
        const <ContactMessage>[];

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
                          'messages'.tr(),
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
                    'accountMessagesSubtitle'.tr(),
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
            /// MESSAGES
            ///
            if (contactMessages.isNotEmpty)
              SliverList.builder(
                itemCount: contactMessages.length,
                findChildIndexCallback: (key) {
                  final index = contactMessages.indexWhere(
                    (message) => ValueKey(message.id) == key,
                  );
                  return index == -1 ? null : index;
                },
                itemBuilder: (context, index) {
                  final message = contactMessages[index];

                  final listTileKey = ValueKey(message.id);

                  final listTile = MessageListTile(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      openViewMessageSheet(
                        context,
                        message: message,
                      );
                    },
                    message: message,
                  );

                  if (index >= 6) {
                    return KeyedSubtree(
                      key: listTileKey,
                      child: listTile,
                    );
                  }

                  return Animate(
                    key: listTileKey,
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
            if (contactMessages.isEmpty) MessagesEmpty(),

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
