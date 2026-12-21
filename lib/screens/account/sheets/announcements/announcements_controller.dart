import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import '../../../../models/notification/announcement.dart';
import '../../../../services/firebase_service.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../announcement_add/announcement_add_sheet.dart';

// TODO: Refactor this to be consistent with other controllers

const announcementLanguageLabels = {
  'en': 'English',
  'hr': 'Hrvatski',
};

const announcementTitleMaxLength = 80;
const announcementBodyMaxLength = 300;

typedef AnnouncementSubmission = ({
  String id,
  Map<String, AnnouncementTranslation> copy,
});

typedef AnnouncementsState = ({
  AnnouncementSubmission? submission,
  bool isPublishing,
  String? publishResultKey,
  bool isRetrying,
  String? retryResultKey,
});

class AnnouncementsController extends ValueNotifier<AnnouncementsState> implements Disposable {
  final FirebaseService firebase;
  final titles = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };
  final bodies = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };

  late final adminAccess = firebase.getUserMetrics().then(
    (user) => user?.isAdmin == true,
  );

  var isDisposed = false;

  /// Initializes the composer and recent announcement actions
  AnnouncementsController({
    required this.firebase,
  }) : super((
         submission: null,
         isPublishing: false,
         publishResultKey: null,
         isRetrying: false,
         retryResultKey: null,
       ));

  /// Releases the form controllers and ignores pending results after dismissal
  @override
  void onDispose() {
    isDisposed = true;
    for (final controller in [...titles.values, ...bodies.values]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Keeps pending submissions available if the composer is dismissed during publication
  void openAnnouncementAddSheet(BuildContext context) {
    HapticFeedback.lightImpact();

    showBlurredModalBottomSheet(
      context: context,
      builder: (context) => AnnouncementAddSheet(),
    );
  }

  /// Validates trimmed text against the callable's length limits
  String? validateCopy(String? value, int maxLength) {
    final text = value?.trim() ?? '';
    if (text.isEmpty || text.length > maxLength) {
      return 'announcementInvalidText'.tr(args: [maxLength.toString()]);
    }
    return null;
  }

  /// Enables preview only when every title and message fits the publication limits
  bool get canPreview => announcementLanguageLabels.keys.every(
    (locale) =>
        validateCopy(
              titles[locale]!.text,
              announcementTitleMaxLength,
            ) ==
            null &&
        validateCopy(
              bodies[locale]!.text,
              announcementBodyMaxLength,
            ) ==
            null,
  );

  /// Validates both translations and publishes the previewed copy after confirmation
  Future<bool> preview({
    required Future<bool?> Function(Map<String, AnnouncementTranslation> copy) confirm,
  }) async {
    if (isDisposed || value.submission != null || !canPreview) {
      return false;
    }

    final copy = {
      for (final locale in announcementLanguageLabels.keys)
        locale: (
          title: titles[locale]!.text.trim(),
          body: bodies[locale]!.text.trim(),
        ),
    };

    if (await confirm(copy) == true && !isDisposed && value.submission == null) {
      return publish(submission: (id: const Uuid().v4(), copy: copy));
    }
    return false;
  }

  /// Reuses the same ID and copy when the previous publish outcome is unknown
  Future<bool> publish({AnnouncementSubmission? submission}) async {
    final pending = value.submission ?? submission;
    if (isDisposed || value.isPublishing || pending == null) {
      return false;
    }

    updatePublishState(submission: pending, isPublishing: true);
    try {
      await firebase.publishAnnouncement(id: pending.id, copy: pending.copy);
    } catch (_) {
      updatePublishState(
        submission: pending,
        isPublishing: false,
        resultKey: 'announcementPublishFailure',
      );
      return false;
    }

    if (isDisposed) {
      return false;
    }

    for (final controller in [...titles.values, ...bodies.values]) {
      controller.clear();
    }
    updatePublishState(
      submission: null,
      isPublishing: false,
      resultKey: 'announcementPublished',
    );
    return true;
  }

  /// Retries rejected pushes for one existing announcement at a time
  Future<void> retryPushes(String id) async {
    if (isDisposed || value.isRetrying) {
      return;
    }

    updateRetryState(isRetrying: true);
    String? resultKey;
    try {
      await firebase.publishAnnouncement(id: id);
    } catch (_) {
      resultKey = 'announcementRetryFailure';
    } finally {
      updateRetryState(isRetrying: false, resultKey: resultKey);
    }
  }

  /// Updates publication state while preserving the recent announcement retry state
  void updatePublishState({
    required AnnouncementSubmission? submission,
    required bool isPublishing,
    String? resultKey,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      submission: submission,
      isPublishing: isPublishing,
      publishResultKey: resultKey,
      isRetrying: value.isRetrying,
      retryResultKey: value.retryResultKey,
    );
  }

  /// Updates the recent announcement retry while preserving publication state
  void updateRetryState({
    required bool isRetrying,
    String? resultKey,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      submission: value.submission,
      isPublishing: value.isPublishing,
      publishResultKey: value.publishResultKey,
      isRetrying: isRetrying,
      retryResultKey: resultKey,
    );
  }
}
