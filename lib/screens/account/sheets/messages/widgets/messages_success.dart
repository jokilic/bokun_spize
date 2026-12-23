import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../models/contact_message/contact_message.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import 'message_list_tile.dart';

class MessagesSuccess extends StatelessWidget {
  final List<ContactMessage> contactMessages;
  final void Function(
    BuildContext context, {
    required ContactMessage message,
  })
  onMessagePressed;

  const MessagesSuccess({
    required this.contactMessages,
    required this.onMessagePressed,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
    itemCount: contactMessages.length,
    itemKey: (index) => ValueKey(
      contactMessages[index].id,
    ),
    staggerOffset: 3,
    findChildIndexCallback: (key) {
      final index = contactMessages.indexWhere(
        (message) => ValueKey(message.id) == key,
      );
      return index == -1 ? null : index;
    },
    itemBuilder: (context, index) {
      final message = contactMessages[index];

      return MessageListTile(
        onPressed: () {
          HapticFeedback.lightImpact();
          onMessagePressed(
            context,
            message: message,
          );
        },
        message: message,
        isNotReplied: message.reply == null,
      );
    },
  );
}
