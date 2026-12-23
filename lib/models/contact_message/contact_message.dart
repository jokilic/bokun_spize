import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/typedefs.dart';
import '../notification/support_reply.dart';

class ContactMessage {
  final String id;
  final String message;
  final String userUid;
  final String userEmail;
  final String appVersion;
  final String platform;
  final DateTime createdAt;
  final ContactReply? reply;

  ContactMessage({
    required this.id,
    required this.message,
    required this.userUid,
    required this.userEmail,
    required this.appVersion,
    required this.platform,
    required this.createdAt,
    this.reply,
  });

  /// Reads both current timestamps and legacy ISO dates
  factory ContactMessage.fromMap(
    Map<String, dynamic> map, {
    required String id,
  }) => ContactMessage(
    id: id,
    message: map['message'],
    userUid: map['userUid'],
    userEmail: map['userEmail'],
    appVersion: map['appVersion'],
    platform: map['platform'],
    createdAt: switch (map['createdAt']) {
      final Timestamp timestamp => timestamp.toDate(),
      final String date => DateTime.parse(date),
      _ => throw const FormatException('Invalid contact message timestamp'),
    },
    reply: parseContactReply(map['reply']),
  );

  String toJson() => json.encode({
    ...toMap(),
    'createdAt': createdAt.toIso8601String(),
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'message': message,
    'userUid': userUid,
    'userEmail': userEmail,
    'appVersion': appVersion,
    'platform': platform,
    'createdAt': Timestamp.fromDate(createdAt),
  };

  @override
  String toString() => 'ContactMessage(id: $id, message: $message, userUid: $userUid, userEmail: $userEmail, appVersion: $appVersion, platform: $platform, createdAt: $createdAt)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContactMessage &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          message == other.message &&
          userUid == other.userUid &&
          userEmail == other.userEmail &&
          appVersion == other.appVersion &&
          platform == other.platform &&
          createdAt == other.createdAt &&
          reply == other.reply;

  @override
  int get hashCode => Object.hash(id, message, userUid, userEmail, appVersion, platform, createdAt, reply);
}
