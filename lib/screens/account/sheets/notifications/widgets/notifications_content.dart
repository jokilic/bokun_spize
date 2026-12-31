import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../../services/remote_config_service.dart';
import '../../../../../util/dependencies.dart';
import '../notifications_controller.dart';
import 'notifications_empty.dart';
import 'notifications_error.dart';
import 'notifications_loading.dart';
import 'notifications_success.dart';

class NotificationsContent extends WatchingWidget {
  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<NotificationsController>();

    final (:settings, :permissionStatus, :isUpdatingPermission, :isLoading, :hasError) = watchPropertyValue(
      (controller) {
        final state = controller.value;

        return (
          settings: state.settings,
          permissionStatus: state.permissionStatus,
          isUpdatingPermission: state.isUpdatingPermission,
          isLoading: state.isLoading,
          hasError: state.error != null,
        );
      },
      target: controller,
    );
    final showSummary = watchPropertyValue<RemoteConfigService, bool>(
      (service) => service.value.aiDailySummaryEnabled,
    );

    ///
    /// SUCCESS
    ///
    if (settings != null && permissionStatus != null) {
      return NotificationsSuccess(
        showSummary: showSummary,
        settings: settings,
        isUpdatingPermission: isUpdatingPermission,
        permissionGranted: controller.permissionGranted,
        permissionStatusText: controller.permissionStatusText,
        weighReminderTime: controller.getWeighReminderTime(context),
        dailySummaryTime: controller.getDailySummaryTime(context),
        handlePermissionStatusPressed: controller.handlePermissionStatusPressed,
        handleSettingsPressed: controller.handleSettingsPressed,
        updateWeighReminderTimeViaPicker: controller.updateWeighReminderTimeViaPicker,
        updateDailySummaryTimeViaPicker: controller.updateDailySummaryTimeViaPicker,
      );
    }

    ///
    /// LOADING
    ///
    if (isLoading) {
      return NotificationsLoading();
    }

    ///
    /// ERROR
    ///
    if (hasError) {
      return NotificationsError();
    }

    ///
    /// EMPTY
    ///
    return NotificationsEmpty();
  }
}
