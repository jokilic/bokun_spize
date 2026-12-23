import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/typedefs.dart';

enum SupportReplyPushStatus {
  pending,
  accepted,
  partial,
  noDevices,
  failed,
}

class SupportReply {
  final String id;
  final String text;
  final DateTime sentAt;
  final String? originalMessage;

  const SupportReply({
    required this.id,
    required this.text,
    required this.sentAt,
    this.originalMessage,
  });

  factory SupportReply.fromMap(Map<String, dynamic> map, {required String id}) => SupportReply(
    id: id,
    text: map['text'] as String,
    sentAt: (map['sentAt'] as Timestamp).toDate(),
    originalMessage: map['originalMessage'] as String?,
  );
}

ContactReply? parseContactReply(Object? data) {
  if (data is! Map || data['text'] is! String || data['pushStatus'] is! String) {
    return null;
  }

  final pushStatus = SupportReplyPushStatus.values.asNameMap()[data['pushStatus']];
  if (pushStatus == null) {
    return null;
  }

  return (text: data['text'] as String, pushStatus: pushStatus);
}

extension ContactReplyRequest on SupportReplyDraft {
  /// Encodes the draft for the support reply callable
  Map<String, String> toMap() => {'messageId': messageId, 'text': text};
}
