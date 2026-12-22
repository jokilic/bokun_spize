import 'package:cloud_firestore/cloud_firestore.dart';

import '../../util/typedefs.dart';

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
  final Map<String, AnnouncementTranslation> copy;
  final Map<String, AnnouncementPushStatus> pushStatus;

  const Announcement({
    required this.id,
    required this.sentAt,
    required this.copy,
    required this.pushStatus,
  });

  /// Parses the published announcement and its per-language push status
  factory Announcement.fromMap(Map<String, dynamic> map, {required String id}) {
    final copy = map['copy'] as Map;
    final pushStatus = map['pushStatus'] as Map;

    return Announcement(
      id: id,
      sentAt: (map['sentAt'] as Timestamp).toDate(),
      copy: {
        for (final locale in ['en', 'hr'])
          locale: (
            title: copy[locale]['title'] as String,
            body: copy[locale]['body'] as String,
          ),
      },
      pushStatus: {
        for (final locale in ['en', 'hr']) locale: AnnouncementPushStatus.values.asNameMap()[pushStatus[locale]] ?? AnnouncementPushStatus.unconfirmed,
      },
    );
  }

  /// Returns the app-language copy with English as the fallback
  AnnouncementTranslation forLanguage(String locale) => copy[locale] ?? copy['en']!;
}
