import 'dart:developer';

import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:uuid/uuid.dart';

import '../../../../services/firebase_service.dart';
import '../../../../util/announcements.dart';
import '../../../../util/typedefs.dart';

class AnnouncementAddController extends ValueNotifier<({AnnouncementSubmission? submission, bool isPublishing, String? publishResultKey})> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;

  AnnouncementAddController({
    required this.firebase,
  }) : super((
         submission: null,
         isPublishing: false,
         publishResultKey: null,
       )) {
    englishTitle.addListener(notifyListeners);
    englishBody.addListener(notifyListeners);
    croatianTitle.addListener(notifyListeners);
    croatianBody.addListener(notifyListeners);
  }

  ///
  /// DISPOSE
  ///

  /// Releases the text fields and stops updates when the sheet closes
  @override
  void onDispose() {
    isDisposed = true;

    englishTitle.dispose();
    englishBody.dispose();
    croatianTitle.dispose();
    croatianBody.dispose();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;

  final englishTitle = TextEditingController();
  final englishBody = TextEditingController();
  final croatianTitle = TextEditingController();
  final croatianBody = TextEditingController();

  ///
  /// GETTERS
  ///

  /// Counts the trimmed English title characters
  int get englishTitleLength => englishTitle.text.trim().length;

  /// Counts the trimmed English message characters
  int get englishBodyLength => englishBody.text.trim().length;

  /// Counts the trimmed Croatian title characters
  int get croatianTitleLength => croatianTitle.text.trim().length;

  /// Counts the trimmed Croatian message characters
  int get croatianBodyLength => croatianBody.text.trim().length;

  /// Locks the confirmed text for publishing and retries
  bool get readOnly => value.submission != null;

  /// Enables preview for valid translations and retry for a confirmed submission
  bool get canSubmit =>
      !value.isPublishing &&
      (readOnly ||
          (englishTitleLength > 0 &&
              englishTitleLength <= announcementTitleMaxLength &&
              englishBodyLength > 0 &&
              englishBodyLength <= announcementBodyMaxLength &&
              croatianTitleLength > 0 &&
              croatianTitleLength <= announcementTitleMaxLength &&
              croatianBodyLength > 0 &&
              croatianBodyLength <= announcementBodyMaxLength));

  /// Selects the button label for the current publishing state
  String get actionKey {
    if (value.isPublishing) {
      return 'announcementPublishing';
    }

    return readOnly ? 'announcementRetry' : 'announcementPreview';
  }

  ///
  /// METHODS
  ///

  /// Previews new translations or retries the same confirmed submission
  Future<void> submit(
    BuildContext context, {
    required Future<bool?> Function(Map<String, AnnouncementTranslation> copy) confirm,
  }) async {
    if (isDisposed || !canSubmit) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();

    var pending = value.submission;

    if (pending == null) {
      final copy = {
        'en': (
          title: englishTitle.text.trim(),
          body: englishBody.text.trim(),
        ),
        'hr': (
          title: croatianTitle.text.trim(),
          body: croatianBody.text.trim(),
        ),
      };

      final confirmed = await confirm(copy);

      if (confirmed != true || isDisposed || readOnly || !context.mounted) {
        return;
      }

      pending = (
        id: const Uuid().v4(),
        copy: copy,
      );
    }

    /// Keep the same ID on retry in case Firebase already published the announcement
    value = (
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

      if (!isDisposed) {
        value = (
          submission: pending,
          isPublishing: false,
          publishResultKey: 'announcementPublishFailure',
        );
      }
      return;
    }

    if (isDisposed) {
      return;
    }

    englishTitle.clear();
    englishBody.clear();
    croatianTitle.clear();
    croatianBody.clear();

    value = (
      submission: null,
      isPublishing: false,
      publishResultKey: null,
    );

    if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.pop(context);
    }
  }
}
