import 'dart:developer';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import '../../../../services/firebase_service.dart';
import '../../../../util/announcements.dart';
import '../../../../util/null_state.dart';
import '../../../../util/typedefs.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../announcement_add/announcement_add_sheet.dart';

class AnnouncementsController
    extends
        ValueNotifier<
          ({
            AnnouncementSubmission? submission,
            bool isPublishing,
            String? publishResultKey,
            bool isRetrying,
            String? retryResultKey,
          })
        >
    implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;

  AnnouncementsController({
    required this.firebase,
  }) : super((
         submission: null,
         isPublishing: false,
         publishResultKey: null,
         isRetrying: false,
         retryResultKey: null,
       ));

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    isDisposed = true;

    for (final controller in [...titles.values, ...bodies.values]) {
      controller.dispose();
    }

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;

  late final adminAccess = firebase.getUserMetrics().then(
    (user) => user?.isAdmin == true,
  );

  final titles = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };

  final bodies = {
    for (final locale in announcementLanguageLabels.keys) locale: TextEditingController(),
  };

  ///
  /// GETTERS
  ///

  /// Enables preview when the title and message are valid in every language
  bool get canPreview {
    for (final locale in announcementLanguageLabels.keys) {
      final title = titles[locale]!.text.trim();
      final body = bodies[locale]!.text.trim();

      if (title.isEmpty || title.length > announcementTitleMaxLength || body.isEmpty || body.length > announcementBodyMaxLength) {
        return false;
      }
    }

    return true;
  }

  ///
  /// METHODS
  ///

  /// Opens the add announcement sheet with the current draft
  void openAnnouncementAddSheet(BuildContext context) {
    HapticFeedback.lightImpact();

    showBlurredModalBottomSheet(
      context: context,
      builder: (context) => AnnouncementAddSheet(
        controller: this,
      ),
    );
  }

  /// Triggered when the user presses the preview button
  Future<bool> preview({
    required Future<bool?> Function(Map<String, AnnouncementTranslation> copy) confirm,
  }) async {
    if (isDisposed || value.submission != null || !canPreview) {
      return false;
    }

    /// Publish the exact translations shown in the preview
    final copy = {
      for (final locale in announcementLanguageLabels.keys)
        locale: (
          title: titles[locale]!.text.trim(),
          body: bodies[locale]!.text.trim(),
        ),
    };

    final confirmed = await confirm(copy);

    if (confirmed != true || isDisposed || value.submission != null) {
      return false;
    }

    return publish(
      submission: (
        id: const Uuid().v4(),
        copy: copy,
      ),
    );
  }

  /// Publishes a confirmed announcement or retries a failed submission
  Future<bool> publish({AnnouncementSubmission? submission}) async {
    /// Reuse the same ID on retry in case Firebase already published the announcement
    final pending = value.submission ?? submission;

    if (isDisposed || value.isPublishing || pending == null) {
      return false;
    }

    updateState(
      submission: pending,
      isPublishing: true,
      publishResultKey: null,
    );

    try {
      await firebase.publishAnnouncement(
        id: pending.id,
        copy: pending.copy,
      );
    } catch (error) {
      log(
        'Publishing announcement failed',
        error: error,
      );

      updateState(
        isPublishing: false,
        publishResultKey: 'announcementPublishFailure',
      );
      return false;
    }

    if (isDisposed) {
      return false;
    }

    /// Clear the form only after Firebase confirms publication
    for (final controller in [...titles.values, ...bodies.values]) {
      controller.clear();
    }

    updateState(
      submission: null,
      isPublishing: false,
      publishResultKey: 'announcementPublished',
    );
    return true;
  }

  /// Retries failed push notifications for an existing announcement
  Future<void> retryPushes(String id) async {
    if (isDisposed || value.isRetrying) {
      return;
    }

    updateState(
      isRetrying: true,
      retryResultKey: null,
    );

    String? resultKey;

    try {
      await firebase.publishAnnouncement(
        id: id,
      );
    } catch (error) {
      log(
        'Retrying announcement push notifications failed',
        error: error,
      );

      resultKey = 'announcementRetryFailure';
    } finally {
      updateState(
        isRetrying: false,
        retryResultKey: resultKey,
      );
    }
  }

  /// Updates `state`
  void updateState({
    Object? submission = nullStateNoChange,
    bool? isPublishing,
    Object? publishResultKey = nullStateNoChange,
    bool? isRetrying,
    Object? retryResultKey = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      submission: identical(submission, nullStateNoChange) ? value.submission : submission as AnnouncementSubmission?,
      isPublishing: isPublishing ?? value.isPublishing,
      publishResultKey: identical(publishResultKey, nullStateNoChange) ? value.publishResultKey : publishResultKey as String?,
      isRetrying: isRetrying ?? value.isRetrying,
      retryResultKey: identical(retryResultKey, nullStateNoChange) ? value.retryResultKey : retryResultKey as String?,
    );
  }
}
