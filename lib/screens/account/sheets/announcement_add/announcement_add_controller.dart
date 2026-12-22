import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../../util/typedefs.dart';

class AnnouncementAddController extends ValueNotifier<bool> implements Disposable {
  /// Starts with an incomplete announcement
  AnnouncementAddController() : super(false);

  final englishTitleTextEditingController = TextEditingController();
  final englishBodyTextEditingController = TextEditingController();
  final croatianTitleTextEditingController = TextEditingController();
  final croatianBodyTextEditingController = TextEditingController();

  /// Tracks whether both translations are complete
  void init() {
    englishTitleTextEditingController.addListener(validateTextFields);
    englishBodyTextEditingController.addListener(validateTextFields);
    croatianTitleTextEditingController.addListener(validateTextFields);
    croatianBodyTextEditingController.addListener(validateTextFields);
  }

  /// Releases the text fields and their listeners
  @override
  void onDispose() {
    englishTitleTextEditingController.dispose();
    englishBodyTextEditingController.dispose();
    croatianTitleTextEditingController.dispose();
    croatianBodyTextEditingController.dispose();
    super.dispose();
  }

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

    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).pop<AnnouncementSubmission>((
      id: const Uuid().v4(),
      copy: {
        'en': (
          title: englishTitleTextEditingController.text.trim(),
          body: englishBodyTextEditingController.text.trim(),
        ),
        'hr': (
          title: croatianTitleTextEditingController.text.trim(),
          body: croatianBodyTextEditingController.text.trim(),
        ),
      },
    ));
  }
}
