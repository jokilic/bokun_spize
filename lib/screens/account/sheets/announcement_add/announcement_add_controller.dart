import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../../models/localized_value.dart';
import '../../../../util/typedefs.dart';

class AnnouncementAddController extends ValueNotifier<bool> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  AnnouncementAddController() : super(false);

  ///
  /// INIT
  ///

  void init() {
    englishTitleTextEditingController.addListener(validateTextFields);
    englishBodyTextEditingController.addListener(validateTextFields);
    croatianTitleTextEditingController.addListener(validateTextFields);
    croatianBodyTextEditingController.addListener(validateTextFields);
  }

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    englishTitleTextEditingController.dispose();
    englishBodyTextEditingController.dispose();
    croatianTitleTextEditingController.dispose();
    croatianBodyTextEditingController.dispose();

    englishTitleFocusNode.dispose();
    englishBodyFocusNode.dispose();
    croatianTitleFocusNode.dispose();
    croatianBodyFocusNode.dispose();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  late final englishTitleTextEditingController = TextEditingController();
  late final englishBodyTextEditingController = TextEditingController();
  late final croatianTitleTextEditingController = TextEditingController();
  late final croatianBodyTextEditingController = TextEditingController();

  late final englishTitleFocusNode = FocusNode();
  late final englishBodyFocusNode = FocusNode();
  late final croatianTitleFocusNode = FocusNode();
  late final croatianBodyFocusNode = FocusNode();

  ///
  /// METHODS
  ///

  /// Enables submission when all four fields contain text
  void validateTextFields() {
    value =
        englishTitleTextEditingController.text.trim().isNotEmpty &&
        englishBodyTextEditingController.text.trim().isNotEmpty &&
        croatianTitleTextEditingController.text.trim().isNotEmpty &&
        croatianBodyTextEditingController.text.trim().isNotEmpty;
  }

  /// Returns both translations to the account screen for publication
  void onSubmit(BuildContext context) {
    if (!value || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    /// Dismiss keyboard
    FocusManager.instance.primaryFocus?.unfocus();

    /// Generate new `submission`
    final submission = (
      id: const Uuid().v4(),
      announcement: LocalizedValue<AnnouncementTranslation>(
        en: (
          title: englishTitleTextEditingController.text.trim(),
          body: englishBodyTextEditingController.text.trim(),
        ),
        hr: (
          title: croatianTitleTextEditingController.text.trim(),
          body: croatianBodyTextEditingController.text.trim(),
        ),
      ),
    );

    /// Pop `AnnouncementAddSheet` with passed `submission`
    Navigator.of(context).pop<AnnouncementSubmission>(submission);
  }
}
