import 'dart:developer';

import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../../services/firebase_service.dart';
import '../../../../util/null_state.dart';
import '../../../../util/typedefs.dart';

class AnnouncementAddController extends ValueNotifier<({bool textFieldsValid, AnnouncementSubmission? submission, bool isLoading})> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;

  AnnouncementAddController({
    required this.firebase,
  }) : super((
         textFieldsValid: false,
         submission: null,
         isLoading: false,
       ));

  ///
  /// INIT
  ///

  void init() {
    /// Validation listeners
    englishTitleTextEditingController.addListener(
      validateTextFields,
    );
    englishBodyTextEditingController.addListener(
      validateTextFields,
    );

    croatianTitleTextEditingController.addListener(
      validateTextFields,
    );
    croatianBodyTextEditingController.addListener(
      validateTextFields,
    );
  }

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    isDisposed = true;

    englishTitleTextEditingController.dispose();
    englishBodyTextEditingController.dispose();
    croatianTitleTextEditingController.dispose();
    croatianBodyTextEditingController.dispose();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;

  late final englishTitleTextEditingController = TextEditingController();
  late final englishBodyTextEditingController = TextEditingController();

  late final croatianTitleTextEditingController = TextEditingController();
  late final croatianBodyTextEditingController = TextEditingController();

  ///
  /// METHODS
  ///

  /// Triggered on every `TextField` change
  /// Validates values
  /// Updates submit button state
  void validateTextFields() {
    /// Parse english values
    final englishTitle = englishTitleTextEditingController.text.trim();
    final englishBody = englishBodyTextEditingController.text.trim();

    /// Parse croatian values
    final croatianTitle = croatianTitleTextEditingController.text.trim();
    final croatianBody = croatianBodyTextEditingController.text.trim();

    /// Validate values
    final validation = englishTitle.isNotEmpty && englishBody.isNotEmpty && croatianTitle.isNotEmpty && croatianBody.isNotEmpty;

    /// Update `state` with new validation
    updateState(
      textFieldsValid: validation,
    );
  }

  /// Submits new announcement
  Future<void> onSubmit(BuildContext context) async {
    /// Validation failed, don't do anything
    if (isDisposed || !value.textFieldsValid) {
      return;
    }

    /// Dismiss keyboard
    FocusManager.instance.primaryFocus?.unfocus();

    /// Check if there's a submission waiting to be handled
    var pending = value.submission;

    /// Generate new submission values
    if (pending == null) {
      final copy = {
        'en': (
          title: englishTitleTextEditingController.text.trim(),
          body: englishBodyTextEditingController.text.trim(),
        ),
        'hr': (
          title: croatianTitleTextEditingController.text.trim(),
          body: croatianBodyTextEditingController.text.trim(),
        ),
      };

      if (isDisposed || !context.mounted) {
        return;
      }

      /// Generate new submission
      pending = (
        id: const Uuid().v4(),
        copy: copy,
      );
    }

    /// Keep the same ID on retry in case `Firebase` already published the announcement
    updateState(
      submission: pending,
      isLoading: true,
    );

    /// Trigger `Firebase`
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

      /// Remove loading `state`
      if (!isDisposed) {
        updateState(
          submission: pending,
          isLoading: false,
        );
      }

      return;
    }

    if (isDisposed) {
      return;
    }

    updateState(
      submission: null,
      isLoading: false,
    );

    /// Dismiss sheet
    if (context.mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  }

  /// Updates `state`
  void updateState({
    bool? textFieldsValid,
    Object? submission = nullStateNoChange,
    bool? isLoading,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      textFieldsValid: textFieldsValid ?? value.textFieldsValid,
      submission: identical(submission, nullStateNoChange) ? value.submission : submission as AnnouncementSubmission?,
      isLoading: isLoading ?? value.isLoading,
    );
  }
}
