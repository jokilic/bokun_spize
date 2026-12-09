import 'package:cloud_firestore/cloud_firestore.dart';

enum SupportReplyPushStatus {
  pending,
  accepted,
  partial,
  noDevices,
  failed,
}

typedef ContactReply = ({String text, SupportReplyPushStatus pushStatus});

class SupportReply {
  final String id;
  final String text;
  final DateTime sentAt;

  const SupportReply({
    required this.id,
    required this.text,
    required this.sentAt,
  });

  /// Reads a reply from the signed-in user's notification history
  factory SupportReply.fromMap(Map<String, dynamic> map, {required String id}) => SupportReply(
    id: id,
    text: map['text'] as String,
    sentAt: (map['sentAt'] as Timestamp).toDate(),
  );
}

/// Reads the reply and delivery status returned to the admin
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
