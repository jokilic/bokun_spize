import 'dart:developer';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';

import '../../../../services/firebase_service.dart';
import '../../../../util/null_state.dart';
import '../../../../widgets/blurred_modal_bottom_sheet.dart';
import '../announcement_add/announcement_add_sheet.dart';

class AnnouncementsController
    extends
        ValueNotifier<
          ({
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
         isRetrying: false,
         retryResultKey: null,
       ));

  ///
  /// DISPOSE
  ///

  /// Stops retry updates when the sheet closes
  @override
  void onDispose() {
    isDisposed = true;

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;

  late final adminAccess = firebase.getUserMetrics().then(
    (user) => user?.isAdmin == true,
  );

  ///
  /// METHODS
  ///

  /// Opens the add announcement sheet
  void openAnnouncementAddSheet(BuildContext context) {
    HapticFeedback.lightImpact();

    showBlurredModalBottomSheet(
      context: context,
      builder: (context) => AnnouncementAddSheet(),
    );
  }

  /// Updates the push notification retry state
  void updateState({
    bool? isRetrying,
    Object? retryResultKey = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      isRetrying: isRetrying ?? value.isRetrying,
      retryResultKey: identical(retryResultKey, nullStateNoChange) ? value.retryResultKey : retryResultKey as String?,
    );
  }
}
