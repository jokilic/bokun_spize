import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:uuid/uuid.dart';

import '../../models/contact_message/contact_message.dart';
import '../../models/notification/announcement.dart';
import '../../models/user_metrics/user_metrics.dart';
import '../../services/firebase_service.dart';
import '../../services/notification_service.dart';
import '../../services/theme_service.dart';
import '../../theme/extensions.dart';
import '../../util/analytics.dart';
import '../../util/app_version.dart';
import '../../util/device_info.dart';
import '../../util/snackbars.dart';
import '../../util/theme.dart';
import '../../util/typedefs.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import 'sheets/account_delete/account_delete_sheet.dart';
import 'sheets/account_name/account_name_sheet.dart';
import 'sheets/announcements/announcements_sheet.dart';
import 'sheets/contact/contact_sheet.dart';
import 'sheets/language/language_sheet.dart';
import 'sheets/macro_goals/macro_goals_sheet.dart';
import 'sheets/messages/messages_sheet.dart';
import 'sheets/notification_history/notification_history_sheet.dart';
import 'sheets/notifications/notifications_sheet.dart';
import 'sheets/theme/theme_sheet.dart';
import 'sheets/user_metrics/user_metrics_sheet.dart';

enum ThemeEnum {
  light,
  dark,
  system,
}

class AccountController extends ValueNotifier<SettingsValues> {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;
  final NotificationService notification;
  final ThemeService theme;

  AccountController({
    required this.firebase,
    required this.notification,
    required this.theme,
  }) : super((
         theme: getThemeEnumFromMode(
           themeMode: theme.value,
         ),
       ));

  ///
  /// METHODS
  ///

  /// Opens [AccountNameSheet]
  Future<void> onEditNamePressed(
    BuildContext context, {
    required String? initialName,
  }) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (sheetContext) => AccountNameSheet(
      initialName: initialName,
      onSavePressed: (newName) async {
        if (newName.isEmpty || newName == initialName) {
          return;
        }

        unawaited(
          HapticFeedback.lightImpact(),
        );
        await firebase.updateUserName(
          newName: newName,
        );
      },
    ),
  );

  /// Opens [UserMetricsSheet]
  Future<void> openUserMetricsSheet(
    BuildContext context, {
    required UserMetrics userMetrics,
  }) async {
    // The form only uses the most recent measurement when the profile has no weight
    final lastWeightTrack = userMetrics.weight == null ? (await firebase.getLatestWeightTracks(pageSize: 1))?.firstOrNull : null;
    if (!context.mounted) {
      return;
    }

    final userMetricsExist = userMetrics.age != null && userMetrics.height != null && userMetrics.weight != null && userMetrics.gender != null;

    final updatedUserMetrics = await showBlurredModalBottomSheet<UserMetrics>(
      context: context,
      builder: (context) => UserMetricsSheet(
        passedUserMetrics: userMetrics,
        lastWeightTrack: lastWeightTrack,
        userMetricsExist: userMetricsExist,
        onSavePressed: ({required newAge, required newGender, required newHeight, required newWeight}) async {
          /// Calculate `UserMetrics` with new values
          final newUserMetrics = userMetrics.copyWith(
            age: newAge,
            gender: newGender,
            height: newHeight,
            weight: newWeight,
          );

          /// Trigger updating in [Firebase]
          final success = await firebase.updateUserMetrics(
            newUserMetrics: newUserMetrics,
          );

          return success ? newUserMetrics : null;
        },
        onDeletePressed: () => firebase.deleteUserMetrics(
          onlyMetricsAndMacros: true,
          onlyMacros: false,
        ),
      ),
    );

    if (updatedUserMetrics == null || !context.mounted) {
      return;
    }

    /// Updating was successful, open [MacroGoalsSheet] with proper `UserMetrics`
    openMacroGoalsSheet(
      context,
      userMetrics: updatedUserMetrics,
      useExistingMacroGoals: false,
    );
  }

  /// Opens [MacroGoalsSheet] with saved or calculated daily goals
  void openMacroGoalsSheet(
    BuildContext context, {
    required UserMetrics userMetrics,
    bool useExistingMacroGoals = true,
  }) {
    final dailyMacroValues = userMetrics.calculateDailyMacroValues(
      useExistingMacroGoals ? userMetrics.dailyCalories : null,
    );

    if (dailyMacroValues == null) {
      return;
    }

    final macroGoalsExist =
        useExistingMacroGoals && userMetrics.dailyCalories != null && userMetrics.dailyProtein != null && userMetrics.dailyCarbs != null && userMetrics.dailyFat != null;

    showBlurredModalBottomSheet(
      context: context,
      builder: (context) => MacroGoalsSheet(
        activeColor: userMetrics.gender == Gender.female ? context.colors.fat : context.colors.carbs,
        bmr: userMetrics.bmr ?? 0,
        initialDailyMacroValues: dailyMacroValues,
        calculateDailyMacroValues: userMetrics.calculateDailyMacroValues,
        macroGoalsExist: macroGoalsExist,
        onSavePressed: (dailyMacroValues) => firebase.updateUserMetrics(
          newUserMetrics: userMetrics.copyWith(
            dailyCalories: dailyMacroValues.calories,
            dailyProtein: dailyMacroValues.protein,
            dailyCarbs: dailyMacroValues.carbs,
            dailyFat: dailyMacroValues.fat,
          ),
        ),
        onDeletePressed: () => firebase.deleteUserMetrics(
          onlyMetricsAndMacros: false,
          onlyMacros: true,
        ),
      ),
    );
  }

  /// Opens [ThemeSheet]
  Future<void> openThemeSheet(
    BuildContext context, {
    required ThemeEnum initialTheme,
  }) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (context) => ThemeSheet(
      showConfirmButton: false,
      initialTheme: initialTheme,
      onThemeChanged: (newTheme) {
        final changed = newTheme != value.theme;

        theme.updateTheme(
          newThemeEnum: newTheme,
        );

        updateState(
          theme: newTheme,
        );

        if (changed) {
          unawaited(
            firebase.analytics.record(
              AnalyticsEvent.themeChanged,
              parameters: {
                'mode': newTheme.name,
              },
            ),
          );
        }
      },
    ),
  );

  /// Opens [LanguageSheet]
  Future<void> openLanguageSheet(
    BuildContext context, {
    required Locale initialLanguage,
  }) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (sheetContext) => LanguageSheet(
      showConfirmButton: false,
      initialLanguage: initialLanguage,
      onLanguageChanged: (newLocale) async {
        final changed = newLocale != context.locale;
        await context.setLocale(newLocale);

        if (changed) {
          unawaited(
            firebase.analytics.record(
              AnalyticsEvent.languageChanged,
              parameters: {
                'language': newLocale.languageCode,
              },
            ),
          );
        }
        await firebase.getAndRefreshNotificationSettings(
          locale: newLocale,
        );
        await notification.synchronizeRegistration(
          locale: newLocale.languageCode,
        );
      },
    ),
  );

  /// Opens [NotificationsSheet]
  Future<void> openNotificationsSheet(BuildContext context) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (sheetContext) => NotificationsSheet(
      locale: sheetContext.locale,
      onHistoryPressed: () => openNotificationHistorySheet(sheetContext),
    ),
  );

  /// Opens [ContactSheet]
  Future<void> openContactSheet(BuildContext context) async {
    unawaited(
      firebase.analytics.record(
        AnalyticsEvent.contactFormOpened,
      ),
    );

    await showBlurredModalBottomSheet(
      context: context,
      builder: (sheetContext) => ContactSheet(
        onSendPressed: (message) async {
          unawaited(
            HapticFeedback.lightImpact(),
          );

          final userUid = firebase.userUid ?? '--';
          final userEmail = firebase.userEmail ?? '--';

          final createdAt = DateTime.now();
          final metadata = await Future.wait<String?>([
            getAppVersion(),
            getDeviceInfo(),
          ]);

          final contactMessage = ContactMessage(
            id: const Uuid().v1(),
            message: message,
            userUid: userUid,
            userEmail: userEmail,
            appVersion: metadata[0] ?? '--',
            platform: metadata[1] ?? '--',
            createdAt: createdAt,
          );

          final success = await firebase.writeContactMessage(
            contactMessage: contactMessage,
          );

          unawaited(
            firebase.analytics.record(
              success ? AnalyticsEvent.contactMessageSent : AnalyticsEvent.contactMessageFailed,
            ),
          );

          if (!context.mounted) {
            return;
          }

          showSnackbar(
            context,
            text: success ? 'accountContactSendSuccess'.tr() : 'accountContactSendFailure'.tr(),
            icon: success ? PhosphorIconsBold.checkCircle : PhosphorIconsBold.warningOctagon,
          );
        },
      ),
    );
  }

  /// Publishes after both announcement sheets close and reports the result
  Future<void> openAnnouncementsSheet(BuildContext context) async {
    /// Open `AnnouncementsSheet`
    final submission = await showBlurredModalBottomSheet<AnnouncementSubmission>(
      context: context,
      sheetHeight: MediaQuery.sizeOf(context).height * 0.75,
      builder: (sheetContext) => AnnouncementsSheet(),
    );

    /// No submission returned, don't do anything
    if (submission == null) {
      return;
    }

    /// Trigger `Firebase` with new `submission`
    final result = await firebase.publishAnnouncement(
      id: submission.id,
      announcement: submission.announcement,
    );

    if (!context.mounted) {
      return;
    }

    /// Generate message for snackbar
    final message = switch (result) {
      AnnouncementPublishResult.published => 'announcementPublishResultPublished'.tr(),
      AnnouncementPublishResult.pushUnconfirmed => 'announcementPublishResultPushUnconfirmed'.tr(),
      AnnouncementPublishResult.publicationUnconfirmed => 'announcementPublishResultPublishUnconfirmed'.tr(),
    };

    /// Show snackbar with publish result
    showSnackbar(
      context,
      text: message,
      icon: result == AnnouncementPublishResult.published ? PhosphorIconsBold.checkCircle : PhosphorIconsBold.warningOctagon,
    );
  }

  /// Opens [MessagesSheet] and sends any reply submitted from it
  Future<void> openMessagesSheet(BuildContext context) async {
    final draft = await showBlurredModalBottomSheet<SupportReplyDraft>(
      context: context,
      sheetHeight: MediaQuery.sizeOf(context).height * 0.75,
      builder: (sheetContext) => MessagesSheet(),
    );

    if (draft == null) {
      return;
    }

    final reply = await firebase.replyToContactMessage(draft);

    if (!context.mounted) {
      return;
    }

    final success = reply != null;
    showSnackbar(
      context,
      text: success ? 'supportReplySent'.tr() : 'supportReplySendFailure'.tr(),
      icon: success ? PhosphorIconsBold.checkCircle : PhosphorIconsBold.warningOctagon,
    );
  }

  /// Opens [NotificationHistorySheet]
  Future<void> openNotificationHistorySheet(BuildContext context) async {
    unawaited(
      firebase.analytics.record(
        AnalyticsEvent.notificationHistoryOpened,
      ),
    );

    await showBlurredModalBottomSheet(
      context: context,
      sheetHeight: MediaQuery.sizeOf(context).height * 0.75,
      builder: (sheetContext) => NotificationHistorySheet(),
    );
  }

  /// Opens [AccountDeleteSheet] and forwards its deletion request
  Future<void> openDeleteAccountSheet(
    BuildContext context, {
    required bool requiresPassword,
    required ConfirmAccountDeletion onDeleteConfirmed,
  }) async => await showBlurredModalBottomSheet(
    context: context,
    builder: (sheetContext) => AccountDeleteSheet(
      deleteWord: 'accountDeleteSheetWord'.tr(),
      requiresPassword: requiresPassword,
      onDeleteConfirmed: onDeleteConfirmed,
    ),
  );

  /// Updates `state`
  void updateState({
    ThemeEnum? theme,
  }) => value = (
    theme: theme ?? value.theme,
  );
}
