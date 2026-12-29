enum AnalyticsEvent {
  login('login'),
  signUp('sign_up'),
  logout('logout'),
  deleteAccount('delete_account'),
  addMealOpened('add_meal_opened'),
  userMetricsSaveFailed('user_metrics_save_failed'),
  macroGoalsSaveFailed('macro_goals_save_failed'),
  userMetricsDeleted('user_metrics_deleted'),
  macroGoalsDeleted('macro_goals_deleted'),
  stepAccessDenied('step_access_denied'),
  accountDeletionCancelled('account_deletion_cancelled'),
  mealSavePending('meal_save_pending'),
  subscriptionStatusChanged('subscription_status_changed'),
  sheetOpened('sheet_opened'),
  entranceViewed('entrance_viewed'),
  notificationViewed('notification_viewed'),
  notificationDeleted('notification_deleted'),
  notificationSettingsOpened('notification_settings_opened'),
  announcementPublished('announcement_published'),
  announcementDeleted('announcement_deleted'),
  messageReplied('message_replied'),
  messageDeleted('message_deleted'),
  accountNameChanged('account_name_changed'),
  profileUpdated('profile_updated'),
  userMetricsOpened('user_metrics_opened'),
  userMetricsCompleted('user_metrics_completed'),
  userMetricsUpdated('user_metrics_updated'),
  userMetricsAbandoned('user_metrics_abandoned'),
  macroGoalsOpened('macro_goals_opened'),
  macroGoalsCalculated('macro_goals_calculated'),
  macroGoalsCustomized('macro_goals_customized'),
  macroGoalsSaved('macro_goals_saved'),
  mealEditFailed('meal_edit_failed'),
  mealCopyFailed('meal_copy_failed'),
  mealDeleteFailed('meal_delete_failed'),
  mealCreationAbandoned('meal_creation_abandoned'),
  loginFailed('login_failed'),
  loginCancelled('login_cancelled'),
  signUpFailed('sign_up_failed'),
  passwordResetFailed('password_reset_failed'),
  weightAdded('weight_added'),
  weightDeleted('weight_deleted'),
  weightHistoryLoaded('weight_history_loaded'),
  weightsRangeChanged('weights_range_changed'),
  walksRangeChanged('walks_range_changed'),
  stepPermissionRequested('step_permission_requested'),
  stepPermissionResult('step_permission_result'),
  healthConnectUnavailable('health_connect_unavailable'),
  voiceInputStarted('voice_input_started'),
  voicePermissionDenied('voice_permission_denied'),
  voiceInitializationFailed('voice_initialization_failed'),
  mealPhotoFailed('meal_photo_failed'),
  mealPhotoRemoved('meal_photo_removed'),
  paywallOpened('paywall_opened'),
  paywallClosed('paywall_closed'),
  paywallOfferLoaded('paywall_offer_loaded'),
  paywallOfferFailed('paywall_offer_failed'),
  paywallRetry('paywall_retry'),
  purchaseStarted('purchase_started'),
  purchaseCompleted('purchase_completed'),
  purchaseFailed('purchase_failed'),
  purchaseCancelled('purchase_cancelled'),
  purchasePending('purchase_pending'),
  restoreStarted('restore_started'),
  restoreCompleted('restore_completed'),
  restoreFailed('restore_failed'),
  subscriptionManagementOpened('subscription_management_opened'),
  subscriptionManagementFailed('subscription_management_failed'),
  subscriptionCheckUnavailable('subscription_check_unavailable'),
  aiUpgradePrompted('ai_upgrade_prompted'),
  aiAccessDenied('ai_access_denied'),
  aiWeeklyLimitReached('ai_weekly_limit_reached'),
  mealSubmitted('meal_submitted'),
  mealSaved('meal_saved'),
  mealSaveFailed('meal_save_failed'),
  mealDetailsOpened('meal_details_opened'),
  mealEdited('meal_edited'),
  mealCopied('meal_copied'),
  mealDeleted('meal_deleted'),
  mealCalendarUsed('meal_calendar_used'),
  mealPhotoAdded('meal_photo_added'),
  voiceInputFinished('voice_input_finished'),
  mealSearchOpened('meal_search_opened'),
  mealSearchCompleted('meal_search_completed'),
  mealSearchResultOpened('meal_search_result_opened'),
  primaryTabViewed('primary_tab_viewed'),
  notificationPermissionResult('notification_permission_result'),
  notificationPreferenceChanged('notification_preference_changed'),
  notificationDestinationOpened('notification_destination_opened'),
  notificationHistoryOpened('notification_history_opened'),
  passwordResetRequested('password_reset_requested'),
  accountDeletionStarted('account_deletion_started'),
  accountDeletionFailed('account_deletion_failed'),
  themeChanged('theme_changed'),
  languageChanged('language_changed'),
  contactFormOpened('contact_form_opened'),
  contactMessageSent('contact_message_sent'),
  contactMessageFailed('contact_message_failed');

  const AnalyticsEvent(this.eventName);

  final String eventName;
}

enum MealSaveFailure {
  validation,
  imageUpload('image_upload'),
  generation,
  quota,
  persistence,
  request;

  const MealSaveFailure([this.customValue]);

  final String? customValue;

  /// Use the stable analytics name for each failure
  String get eventValue => customValue ?? name;
}

enum VoiceInputSurface {
  aiMeal('ai_meal'),
  manualMeal('manual_meal'),
  search('search');

  const VoiceInputSurface(this.eventValue);

  final String eventValue;
}

enum MealAnalyticsMethod {
  manual,
  ai,
}
