import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/typedefs.dart';
import '../localized_value.dart';

enum AnnouncementPublishResult {
  published,
  pushUnconfirmed,
  publicationUnconfirmed,
}

enum AnnouncementPushStatus {
  sending,
  accepted,
  failed,
  unconfirmed,
}

class Announcement {
  final String id;
  final DateTime sentAt;
  final LocalizedValue<AnnouncementTranslation> announcement;
  final LocalizedValue<AnnouncementPushStatus> pushStatus;

  const Announcement({
    required this.id,
    required this.sentAt,
    required this.announcement,
    required this.pushStatus,
  });

  /// Parses the published announcement and its per-language push status
  factory Announcement.fromMap(Map<String, dynamic> map, {required String id}) {
    final announcement = map['announcement'] as Map;
    final pushStatus = map['pushStatus'] as Map;

    return Announcement(
      id: id,
      sentAt: (map['sentAt'] as Timestamp).toDate(),
      announcement: LocalizedValue.fromMap(announcement, parseAnnouncementTranslation),
      pushStatus: parseAnnouncementStatuses(pushStatus),
    );
  }

  /// Returns the app-language announcement with English as the fallback
  AnnouncementTranslation forLanguage(String locale) => announcement.forLanguage(locale);
}

/// Decodes a single title and body pair
AnnouncementTranslation parseAnnouncementTranslation(Object? value) => switch (value) {
  {'title': final String title, 'body': final String body} => (title: title, body: body),
  _ => throw const FormatException('Invalid announcement translation'),
};

/// Shares the status decoder between Firestore and callable responses
LocalizedValue<AnnouncementPushStatus> parseAnnouncementStatuses(Map<Object?, Object?> data) => LocalizedValue.fromMap(
  data,
  (value) => AnnouncementPushStatus.values.asNameMap()[value] ?? AnnouncementPushStatus.unconfirmed,
);

class PublishAnnouncementRequest {
  final String announcementId;
  final LocalizedValue<AnnouncementTranslation>? announcement;

  /// Omits the announcement when retrying delivery
  const PublishAnnouncementRequest({required this.announcementId, this.announcement});

  /// Encodes the publication or retry request
  Map<String, Object?> toMap() => {
    'announcementId': announcementId,
    if (announcement case final content?) 'announcement': content.toMap((text) => {'title': text.title, 'body': text.body}),
  };
}

/// Confirms delivery only when both language pushes were accepted
AnnouncementPublishResult parseAnnouncementPublishResult(Object? response) {
  if (response case {'pushStatus': final Map statuses}) {
    final status = parseAnnouncementStatuses(statuses);
    return status.en == AnnouncementPushStatus.accepted && status.hr == AnnouncementPushStatus.accepted
        ? AnnouncementPublishResult.published
        : AnnouncementPublishResult.pushUnconfirmed;
  }
  return AnnouncementPublishResult.publicationUnconfirmed;
}
