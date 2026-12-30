# Firebase Analytics and Crashlytics

This reference covers the Flutter client’s **98 explicitly logged Analytics events**, **145 distinct non-fatal Crashlytics reasons** and **three fatal reporting paths**. Automatically collected Firebase events, native SDK diagnostics, RevenueCat dashboard integrations and Cloud Functions logs are outside this inventory.

## How to read the tables

- Event names, parameter keys, string values and report reasons are case-sensitive. A dash means the app supplies no parameters. Values are strings unless a numeric type is specified. Optional fields appear only under the conditions shown.
- Count one event type per metric. For example, opening a paywall from AI meal entry can produce `sheet_opened`, `paywall_opened` and `ai_upgrade_prompted` for one interaction. Use `paywall_opened` for impressions.
- All 98 event names live in the [event registry](../lib/util/analytics.dart). Feature code calls [`track()`](../lib/util/tracking.dart), which skips events before service registration. [AnalyticsService](../lib/services/analytics_service.dart) forwards events to Firebase and logs delivery errors locally.
- All non-fatal reports use [`reportHandledError()`](../lib/util/crashlytics.dart). **Direct** calls supply diagnostic information without a callback filter. [CrashlyticsService](../lib/services/crashlytics_service.dart) sends the error type, stack trace, reason and any listed diagnostic information. It logs reporting failures locally.
- **Filtered** reports use the [FirebaseService](../lib/services/firebase_service.dart) callback `firebaseErrorFilter`. It skips socket errors, timeouts and cancelled Apple or Google authorization. For Firebase exceptions it only reports `data-loss`, `failed-precondition`, `internal`, `internal-error`, `operation-not-allowed`, `permission-denied` or `unauthorized`, with `firebase_code=<code>`. Other exception types pass through unless excluded above.
- **Health filter** reports use the walks controller’s `stepErrorFilter` to skip expected permission and device-lock errors.
- Each reason appears once, including all possible image-processing and deletion stages. The inventory includes service methods without current UI callers, such as anonymous sign-in, one-time profile reads, full profile writes, standalone AI access checks and weight updates. A failed operation can generate an Analytics outcome without a Crashlytics report.

## Features

- [Startup and navigation](#startup-and-navigation)
- [Paywall and subscriptions](#paywall-and-subscriptions)
- [Authentication and account deletion](#authentication-and-account-deletion)
- [Profile and preferences](#profile-and-preferences)
- [Meals and search](#meals-and-search)
- [AI meal access and generation](#ai-meal-access-and-generation)
- [Meal photos and cache](#meal-photos-and-cache)
- [Voice input](#voice-input)
- [Weights](#weights)
- [Walks and permissions](#walks-and-permissions)
- [Notifications](#notifications)
- [Support and administration](#support-and-administration)
- [Device information and documents](#device-information-and-documents)

## Startup and navigation

[App entry](../lib/main.dart) · [Service registration](../lib/util/dependencies.dart) · [Tabs](../lib/services/screen_service.dart) · [Sheets](../lib/widgets/blurred_modal_bottom_sheet.dart)

Tabs are `meals`, `weights`, `walks` and `account`. A notification can select the initial tab before the signed-in screen mounts. The sign-out reset skips tab tracking.

`sheet` values are `accountDelete`, `accountName`, `addFood`, `aiAddMeal`, `announcementAdd`, `announcements`, `calendar`, `contact`, `language`, `macroGoals`, `manualAddMeal`, `messages`, `notificationHistory`, `notifications`, `paywall`, `search`, `theme`, `time`, `userMetrics`, `viewAnnouncement`, `viewMeal`, `viewMessage`, `viewNotification` and `weightsAddWeight`.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `entrance_viewed` | — | The signed-out entrance screen initializes. |
| `primary_tab_viewed` | `tab` | Signed-in navigation mounts or switches to a different tracked tab while visible. |
| `sheet_opened` | `sheet` | The shared modal helper is about to push a sheet. Rebuilding the sheet does not trigger another event. |

### Fatal Crashlytics reports

| Handler or reason | Trigger |
| --- | --- |
| `FlutterError.onError` | A Flutter framework error reaches `recordFlutterFatalError` with the framework details. |
| `PlatformDispatcher.instance.onError` | An uncaught main-isolate error reaches `recordError` with the original error and stack trace, with no explicit reason. |
| `App startup failed` | An exception reaches the startup handler in `main` after Crashlytics registration. Earlier initialization failures only reach the local log. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `initialize_app_check` | Direct | Firebase App Check activation throws. |
| `initialize_localization` | Direct | Localization initialization fails. |
| `initialize_preferences` | Direct | Local preferences initialization fails. |
| `display_mode` | Direct | Enabling Android’s high refresh rate throws. |

## Paywall and subscriptions

[Paywall controller](../lib/screens/account/sheets/paywall/paywall_controller.dart) · [Billing service](../lib/services/subscriptions_service.dart) · [Offer pricing](../lib/models/plus_offer.dart)

Paywall `source` values are `account` for the Account subscription action, `aiMeal` for the locked AI action, and `weights` or `walks` for a locked graph range. `product_id` is the store product identifier. A billing error `reason` is a RevenueCat error enum name, `platform` for an unrecognized platform code or `request` for another exception.

Each paywall sheet owns its timer. Results from a previous account are ignored. Closing the sheet ends its timer, but a billing action can still finish for the same account. Use `purchase_completed` for immediate checkout conversions. A later entitlement change can also come from a restore, renewal, expiry or refresh.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `paywall_opened` | `source` | The sheet initializes, including for existing subscribers. |
| `paywall_closed` | `source`, `duration_ms` | The sheet is disposed. Elapsed milliseconds are an integer and include successful checkout and dismissal paths. |
| `paywall_offer_loaded` | `source`, `product_id`, `has_discount` | A free account receives the current monthly offer. The integer flag is `1` for a recognized discount, otherwise `0`. |
| `paywall_offer_failed` | `source`, `reason` | The current offer is missing (`empty`) or loading throws a billing error. |
| `paywall_retry` | `source` | The user retries an empty or failed offer and the controller accepts the retry. |
| `purchase_started` | `source`, `product_id` | An eligible free account starts checkout with a current offer. |
| `purchase_completed` | `source`, `product_id`, `currency`, `value` | Checkout returns active Plus access. `currency` is the store currency code and `value` is the numeric first price shown in currency units, including a recognized discount. Use store receipts to verify actual charges. |
| `purchase_failed` | `source`, `product_id`, `reason` | Checkout returns no active access (`inactive`) or throws a billing error. |
| `purchase_cancelled` | `source`, `product_id` | RevenueCat reports user cancellation. |
| `purchase_pending` | `source`, `product_id` | The store reports a pending payment. |
| `restore_started` | `source` | The controller accepts a restore request, even without an offer. |
| `restore_completed` | `source`, `result` | Restore finishes with Plus access (`active`) or without it (`empty`). |
| `restore_failed` | `source`, `reason` | Restore throws a billing error. |
| `subscription_management_opened` | `source` | The disclosure link or subscriber action successfully launches a store URL, including a fallback. |
| `subscription_management_failed` | `source` | No usable management link opens after all applicable attempts. |
| `subscription_status_changed` | `status` | An active account changes to `free`, `subscribed` or `unavailable`, including initial resolution. Repeated states and `unknown` are skipped. |
| `subscription_check_unavailable` | `source` | Billing enters `unavailable` (`billing`) or the AI callable returns an unavailable access check (`submission`). |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `billing_configuration` | Direct | The selected SDK key is empty or a test key is selected outside debug mode. |
| `RevenueCat initialization failed` | Direct | RevenueCat configuration or listener setup throws. |
| `RevenueCat sign-out failed` | Direct | Logging the previous RevenueCat customer out throws. |
| `RevenueCat status refresh failed` | Direct | Refreshing the current account’s entitlement throws. Unexpired verified access can remain active. |
| `intro_offer_eligibility` | Direct | Apple introductory eligibility lookup throws a platform exception. Regular checkout remains available. |
| `paywall_offer_empty` | Direct | The current offering or monthly package is missing. |
| `paywall_offer` | Direct | Loading the current offer throws while the sheet and request are still current. |
| `purchase_package` | Direct | An unexpected checkout exception reaches the controller for the same account. |
| `restore_purchases` | Direct | The current account’s restore operation throws. |
| `subscription_management` | Direct | All applicable links fail. Includes the source and uses the last exception or a synthetic store-unavailable error. |

The two offer reports, `purchase_package` and `restore_purchases` include the paywall source and decoded billing failure category. A cancelled or pending purchase, an inactive purchase result and an empty restore do not trigger these exception reports.

## Authentication and account deletion

[Entrance controller](../lib/screens/entrance/entrance_controller.dart) · [Authentication service](../lib/services/firebase_service.dart) · [Account screen](../lib/screens/account/account_screen.dart)

`method` uses `email`, `google`, `apple` or `anonymous`. Anonymous login exists as a service method. Social authentication uses Firebase’s new-user flag to choose the success event. Failed social authentication uses the login events because the account type is still unknown.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `sign_up` | `method` | Email registration returns a user or Google or Apple authentication creates a new user. |
| `login` | `method` | Email or anonymous sign-in returns a user, or social sign-in returns an existing user. |
| `login_failed` | `method`, `reason` | Authentication fails. Reasons include Firebase codes, provider enum names, `missing_user`, `missing_token`, `unsupported` and `request`. |
| `login_cancelled` | `method`, `reason` | Google or Apple reports cancellation. The reason is `cancelled`. |
| `sign_up_failed` | `method`, `reason` | Email registration fails with a Firebase code, `missing_user` or `request`. |
| `password_reset_requested` | — | Firebase accepts the password reset email request. |
| `password_reset_failed` | `method`, `reason` | The email reset request fails with a Firebase code or `request`. |
| `logout` | — | Firebase sign-out completes for a previously signed-in account. |
| `account_deletion_started` | — | The deletion service starts, before user and reauthentication checks. |
| `account_deletion_cancelled` | — | The account changes around confirmation or the post-reauthentication callback declines to proceed. |
| `account_deletion_failed` | — | There is no user, reauthentication fails or the deletion workflow throws. A cancelled provider reauthentication also returns failure. |
| `delete_account` | — | The backend acknowledges the deletion request. Background data removal may still be running. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `email_sign_in` | Direct | An exception escapes the email sign-in service to the entrance controller. |
| `email_registration` | Direct | An exception escapes email registration to the entrance controller. |
| `password_reset` | Direct | The entrance controller catches an unexpected password reset exception. |
| `google_sign_in` | Direct | Google’s SDK throws a non-cancellation error or the controller catches an unexpected exception. Provider errors include the enum name. |
| `apple_sign_in` | Direct | Apple authorization throws a non-cancellation error or the controller catches an unexpected exception. Provider errors include the enum name. |
| `signInWithGoogle_unsupported` | Direct | The Google SDK does not support authentication on this device. |
| `signInWithGoogle_missing_token` | Direct | Google returns no usable ID token. |
| `signInWithApple_missing_token` | Direct | Apple returns no usable identity token. |
| `registerUser_missing_user` | Direct | Firebase email account creation returns no user. |
| `delete_account` | Direct | An exception escapes deletion to the account screen. The identically named Analytics event indicates backend acknowledgement. |
| `sign_out_cleanup` | Direct | Resetting navigation or unregistering user controllers after sign-out fails. |
| `Email sign in failed` | Filtered | Firebase email sign-in throws. |
| `Google sign in failed` | Filtered | Google sign-in fails outside its provider-specific exception handler. |
| `Apple sign in failed` | Filtered | Apple sign-in fails outside its provider-specific exception handler. |
| `Anonymous sign in failed` | Filtered | Anonymous sign-in throws. |
| `Email registration failed` | Filtered | Email account creation throws. |
| `Password reset email failed` | Filtered | Sending the password reset email throws. |
| `Saving user metadata failed` | Filtered | The post-authentication profile transaction fails. Authentication keeps its success event. |
| `Signing out failed` | Filtered | Pre-sign-out cleanup or Firebase sign-out throws. The service reports it once. |
| `Email reauthentication failed` | Filtered | Email credential reauthentication throws. |
| `Google reauthentication failed` | Filtered | Google reauthentication throws. |
| `Apple reauthentication failed` | Filtered | Apple reauthentication throws. |
| `account_deletion_reauthenticate` | Filtered | An exception reaches the outer handler during provider selection or reauthentication. |
| `account_deletion_refresh_token` | Filtered | Refreshing the Firebase ID token before deletion throws. |
| `account_deletion_start_deletion` | Filtered | The user check or post-reauthentication confirmation throws. |
| `account_deletion_revoke_apple_token` | Filtered | Revoking the Apple authorization token throws. |
| `account_deletion_disconnect_google` | Filtered | Disconnecting Google throws. |
| `account_deletion_request_deletion` | Filtered | The backend deletion request throws. |
| `account_deletion_sign_out` | Filtered | Local sign-out fails after the backend has accepted deletion. |

## Profile and preferences

[Account controller](../lib/screens/account/account_controller.dart) · [Macro goals](../lib/screens/account/sheets/macro_goals/macro_goals_sheet.dart)

A complete profile has age, height, weight and gender. The events below omit those values and the actual nutrition targets.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `account_name_changed` | — | A changed, nonempty name is successfully written. |
| `user_metrics_opened` | `mode` | The metrics form opens in `setup` for incomplete metrics or `edit` for existing metrics. |
| `user_metrics_completed` | — | The first successful save completes an incomplete profile. |
| `user_metrics_updated` | — | The edit form saves an existing profile successfully. |
| `profile_updated` | — | Either metrics save succeeds. This accompanies the corresponding completion or update event. |
| `user_metrics_save_failed` | — | A metrics write returns failure. |
| `user_metrics_abandoned` | — | The setup sheet closes without completion while no save is in flight, including after a failed attempt. |
| `user_metrics_deleted` | — | The service successfully removes the profile metrics and macro goals together. |
| `macro_goals_opened` | — | The goals sheet opens after initial daily values are available. |
| `macro_goals_calculated` | — | The initial calculation succeeds, including recalculation from an existing calorie target. Sent alongside the open event. |
| `macro_goals_customized` | — | The first valid calorie adjustment recalculates goals in a sheet session. |
| `macro_goals_saved` | — | The goals write succeeds. |
| `macro_goals_save_failed` | — | The goals write returns failure. |
| `macro_goals_deleted` | — | The service successfully removes goals alone. |
| `theme_changed` | `mode` | A different theme is selected. Values are `light`, `dark` and `system`. |
| `language_changed` | `language` | The locale changes. The language code is `en` or `hr`. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `Getting user metrics failed` | Filtered | A one-time profile read throws. |
| `Listening to user metrics failed` | Filtered | The live profile stream or its mapping fails. |
| `Writing user metrics failed` | Filtered | The full profile write method throws. |
| `Updating user name failed` | Filtered | Saving the name throws. |
| `Updating user metrics failed` | Filtered | Saving metrics or goals throws. |
| `Deleting user metrics failed` | Filtered | Clearing goals, clearing metrics with goals or deleting the profile document throws. |

## Meals and search

[Meal flows](../lib/screens/meals/meals_controller.dart) · [Meal list](../lib/screens/meals/meals_screen.dart) · [Search](../lib/screens/search/search_controller.dart)

The new-meal funnel uses `method` values `manual` and `ai`. Edits and copies have separate outcomes. Save duration starts after form submission and excludes time spent filling out the form.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `add_meal_opened` | `method` | A new manual or AI meal form is requested. |
| `meal_creation_abandoned` | `method` | The new-meal sheet returns no submission. |
| `meal_submitted` | `method` | A new-meal form returns a submission. AI submission additionally requires a mounted context and unchanged account. |
| `meal_saved` | `method`, `duration_ms`, `has_photo`, `ai_model` (optional), `ai_generation_ms` (optional), `ai_backend_ms` (optional), `food_count` (optional) | A manual save succeeds or AI generation completes successfully. Timings and food count are integers. `has_photo` is integer `0` or `1`. The four optional fields appear together when AI metrics are available. `ai_model` is a string. |
| `meal_save_failed` | `method`, `reason` | Creation fails with `validation`, `image_upload`, `generation`, `quota`, `persistence` or `request`. AI subscription-required maps to `quota` and unavailable access maps to `request`. |
| `meal_save_pending` | `method` | The AI backend reports that the request is already in progress. The method is `ai`. This response does not also count as a save. |
| `meal_details_opened` | `source` | Details open from `history` or `search`. |
| `meal_calendar_used` | — | The user opens the meal list calendar picker. |
| `meal_edited` | — | A date-only edit or full edit is persisted, before any old image cleanup. |
| `meal_edit_failed` | — | An edit has no date, the replacement image fails, the write fails or the edit handler catches an exception. |
| `meal_copied` | — | A copied meal is successfully written. |
| `meal_copy_failed` | — | Saving the submitted copy returns failure. |
| `meal_deleted` | — | Firestore deletes the meal document, before optional image cleanup. |
| `meal_delete_failed` | — | There is no current user or the meal deletion operation throws. |
| `meal_search_opened` | — | The meal search action opens the search sheet. |
| `meal_search_completed` | `outcome` | A current search of at least three normalized characters finishes with `results`, `empty` or `error`. Retrying after an error can emit a new outcome for the same query. Query text is omitted. |
| `meal_search_result_opened` | — | A search result is opened. The same action emits `meal_details_opened` with `source` set to `search`. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `meal_parse` | Direct | A Firestore meal document cannot be parsed and is skipped. |
| `parse_food` | Direct | A malformed food entry is skipped while parsing a meal. |
| `meal_search` | Direct | Local meal matching or search processing throws. |
| `save_manual_meal` | Direct | The controller catches an exception during manual creation or copying. |
| `save_manual_meal_edit` | Direct | The controller catches an exception while editing a meal. |
| `Getting meals failed` | Filtered | Fetching the meal collection for search throws. |
| `Listening to meals failed` | Filtered | The daily meal stream fails. The service reports before rethrowing to the UI. |
| `Writing meal failed` | Filtered | Creating a meal document, loading placeholder or copy throws. |
| `Updating meal failed` | Filtered | Completing a placeholder or saving a full edit throws. |
| `Updating meal date and time failed` | Filtered | The metadata-preserving date-only update throws. |
| `Deleting meal failed` | Filtered | Meal deletion throws. |
| `Deleting abandoned loading meals failed` | Filtered | Cleanup of stale unfinished entries throws. |

## AI meal access and generation

[AI entry](../lib/screens/ai_add_meal/ai_add_meal_screen.dart) · [Callable result mapping](../lib/models/meal/ai_meal_generation.dart) · [Allowance and recovery](../lib/services/firebase_service.dart)

See [Paywall and subscriptions](#paywall-and-subscriptions) for `subscription_check_unavailable` and [Meals and search](#meals-and-search) for submission and save outcomes.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `ai_weekly_limit_reached` | — | The AI form first sees a locked action or transitions back to locked. The account is free with zero remaining attempts. |
| `ai_access_denied` | `source` | A locked AI save action opens the paywall (`aiMeal`) or the callable rejects a submitted meal as subscription-required (`submission`). |
| `ai_upgrade_prompted` | `source` | A paywall from AI meal entry initializes. The source is `aiMeal`. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `listen_ai_meal_allowance_usage` | Direct | The usage stream, usage parsing or weekly allowance calculation fails. Remaining access becomes unknown. |
| `listen_ai_meal_allowance_limit` | Direct | The shared weekly limit listener fails. Remaining free access becomes unknown. |
| `prepare_ai_meal_save` | Direct | The controller catches an exception preparing the loading meal. |
| `invalid_ai_meal_response` | Direct | The callable response cannot be decoded. The service then tries to recover the result from Firestore. |
| `Checking AI meal access failed` | Filtered | The standalone access-check callable throws. |
| `Listening to AI meal allowance failed` | Filtered | Setting up or forwarding the allowance stream throws. |
| `Canceling AI meal allowance listener failed` | Filtered | Cancelling the usage subscription throws during cleanup. |
| `Preparing AI meal image failed` | Filtered | Reading or preparing the selected image for the callable throws. |
| `generate_ai_meal` | Filtered | An unexpected generation request error reaches the service. Recognized access and quota responses follow the Analytics paths instead. |
| `Could not confirm AI meal generation` | Filtered | Firestore recovery throws after an interrupted or malformed callable response. |

## Meal photos and cache

[Image picker](../lib/util/path.dart) · [BlurHash](../lib/util/meal_image.dart) · [Image cache](../lib/services/cache_service.dart)

Photo `source` is `camera` or `gallery`. Cancelling the picker without a file emits no selection failure. Platform errors containing `access_denied` or `access_restricted` produce the failure event but skip the staged exception report.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `meal_photo_added` | `source`, `surface` | The form receives a prepared image. The surface is `ai_meal` or `manual_meal`. |
| `meal_photo_removed` | `method` | The user removes an image in the form. The method is `ai` or `manual`. |
| `meal_photo_failed` | `source`, `stage` | Image preparation fails at `pick`, `read`, `decode`, `encode` or `save`. This covers local preparation before upload. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `meal_image_pick` | Direct | The platform picker throws. |
| `meal_image_read` | Direct | Reading selected image bytes throws. |
| `decode_meal_image` | Direct | The image decoder returns no image. |
| `meal_image_decode` | Direct | The image decoder throws an exception. |
| `meal_image_encode` | Direct | Orientation correction, camera cropping or WebP encoding throws. |
| `meal_image_save` | Direct | Local directory resolution or file persistence throws. |
| `meal_image` | Direct | Generating the BlurHash preview throws. The meal can continue without it. |
| `read_image_cache` | Direct | Reading the disk cache throws. |
| `image_download_url` | Direct | The owner of a shared download URL request catches a failure. Other waiters skip reporting. |
| `clear_disk_image` | Direct | Disk cache eviction throws. |
| `clear_memory_image` | Direct | Decoded image eviction throws. |
| `Uploading meal image failed` | Filtered | The Firebase Storage upload throws. |
| `Deleting unused meal image failed` | Filtered | Checking references or cleaning up an unused image throws. |
| `Deleting meal image failed` | Filtered | Deleting the stored image throws. A missing object is treated as already removed. |

## Voice input

[Speech service](../lib/services/speech_to_text_service.dart)

`surface` identifies `ai_meal`, `manual_meal` or `search`. Voice events omit transcripts.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `voice_input_started` | `surface` | The recognizer first reports listening for the active session. |
| `voice_input_finished` | `surface`, `outcome` | An active session ends with `recognized`, `empty`, `cancelled`, `denied` or `error`. A start attempt without an available recognizer emits `unavailable` even if no start was logged. |
| `voice_permission_denied` | — | Initialization finds missing permission or an active session receives a permission error. |
| `voice_initialization_failed` | — | Initialization returns unavailable despite permission or an exception occurs during initialization or permission checking. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `initialize_speech` | Direct | Initializing recognition or checking permission throws. |
| `start_speech` | Direct | Starting an active session throws before another callback ends it. |
| `speech_recognition` | Direct | An active recognition callback reports an unexpected error. No match, timeout, cancellation and permission responses are excluded. |
| `stop_speech` | Direct | Stopping an active session throws before another callback ends it. |

## Weights

[Weight controller](../lib/screens/weights/weights_controller.dart) · [Weight graph](../lib/screens/weights/weights_screen.dart)

Graph ranges are strings representing days. A locked selection opens the paywall and skips the range change. Analytics omits measurement values and dates.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `weight_history_loaded` | `page` | A current history read succeeds, including an empty page. `initial` covers the newest page and `older` covers each additional range read. |
| `weight_added` | — | The new weight entry is saved successfully. |
| `weight_deleted` | — | The selected weight entry is deleted successfully. |
| `weights_range_changed` | `range` | The user selects a different accessible range. Values are `3`, `7`, `14`, `30`, `60` and `90`. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `weight_track_parse` | Direct | Parsing a measurement document throws and the entry is skipped. |
| `weight_history` | Direct | The controller catches an unexpected exception while extending history. |
| `Fetching latest weight tracks failed` | Filtered | Fetching recent measurements throws, including the profile prefill lookup. |
| `Fetching weight tracks in range failed` | Filtered | An older history range read throws. |
| `Writing weight track failed` | Filtered | Creating a measurement throws. |
| `Updating weight track failed` | Filtered | The service method for updating a measurement throws. |
| `Deleting weight track failed` | Filtered | Deleting a measurement throws. |

## Walks and permissions

[Walks controller](../lib/screens/walks/walks_controller.dart) · [Walks graph](../lib/screens/walks/walks_screen.dart)

Permission `type` values are `activity` for Android activity recognition, `steps` for step access and `history` for extended Android history. These events measure API calls. The OS may skip a visible prompt. HealthKit does not disclose read permission through its authorization completion result.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `step_permission_requested` | `type` | The controller calls an authorization API. Status checks alone skip this event. |
| `step_permission_result` | `type`, `outcome` | A request returns `granted` or `denied`, or `completed` or `incomplete` for HealthKit steps. A permission-denied exception gives `denied` and other exceptions give `error`. |
| `step_access_denied` | — | A health read reports permission denied while the controller previously considered access authorized. |
| `health_connect_unavailable` | — | The Android availability check reports that Health Connect is unavailable. |
| `walks_range_changed` | `range` | The user selects a different accessible range. Values are `3`, `7`, `14`, `30`, `60`, `90` and `0` for all history. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `walking_detection_failed` | Health filter | A walking detector error is a Dart Error or PlatformException and the controller is still active. |
| `step_refresh` | Health filter | A new current-day refresh error occurs during active refresh. Repeated identical codes are suppressed until recovery or a different error. |
| `step_authorization_status` | Health filter | The HealthKit authorization-status call throws a platform exception before the normal request fallback. |
| `step_history_permission` | Health filter | Checking or requesting extended history access throws. |
| `fetch_steps` | Health filter | Health configuration, authorization or the initial recent-step fetch throws. |
| `graph_step_history` | Health filter | Loading graph or comparison history throws. |
| `remaining_step_history` | Health filter | Backfilling older step history throws. |

The walks controller uses `stepErrorFilter` to skip permission-denied and device-locked health exceptions. Other health exceptions include the error-code name. Reports omit actual step totals.

## Notifications

[Messaging service](../lib/services/notification_service.dart) · [Preferences](../lib/screens/account/sheets/notifications/notifications_controller.dart) · [History detail](../lib/screens/account/sheets/view_notification/view_notification_sheet.dart) · [FCM setup](firebase-cloud-messaging.md)

Opening a push destination and viewing a history item are separate actions. The app records the destination tab for a valid payload even if that tab is already selected. Notification bodies, reminder times and registration IDs are omitted from these events.

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `notification_settings_opened` | — | The account action opens notification settings. |
| `notification_permission_result` | `outcome` | An explicit permission request returns `authorized`, `denied`, `deniedPermanently`, `notDetermined` or `provisional`, or throws (`error`). Passive status refreshes are excluded. |
| `notification_preference_changed` | `preference`, `change` | After a successful write, each changed preference emits `enabled` or `disabled` for `weigh_reminder`, `daily_summary` or `announcements`. A reminder or summary time change emits `schedule`. |
| `notification_destination_opened` | `tab` | A valid push interaction from a background or terminated app routes to `meals`, `weights`, `walks` or `account`. |
| `notification_history_opened` | — | The history sheet is requested from notification settings. |
| `notification_viewed` | `type` | The detail sheet opens for `daily_summary`, `support_reply` or `announcement`. |
| `notification_deleted` | `type` | Deleting a `daily_summary` or `support_reply` from history succeeds. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `request_notification_permission` | Direct | An explicit Firebase Messaging authorization request throws. |
| `notification_permission` | Direct | Reading the current OS authorization status throws. |
| `open_settings` | Direct | Launching the system settings callback throws. |
| `configure_fcm_foreground_presentation` | Direct | Setting iOS foreground delivery options throws. |
| `subscribe_to_opened_fcm_messages` | Direct | Attaching the notification tap listener throws. |
| `notification_message_stream` | Direct | The attached tap stream emits an error. |
| `initial_fcm_message` | Direct | Retrieving or handling the launch notification throws. |
| `observe_auth` | Direct | Attaching the notification service’s authentication listener throws. |
| `notification_auth_stream` | Direct | The authentication stream emits an error. |
| `observe_notification_settings` | Direct | Attaching the user’s preferences listener throws. |
| `notification_settings_stream` | Direct | The preferences stream emits an error and registration retry is scheduled. |
| `parse_notification_settings` | Direct | The listener receives a settings snapshot that cannot be parsed. |
| `subscribe_to_fcm_registrations` | Direct | Attaching the FCM registration or unregistration listener throws. |
| `notification_registration_stream` | Direct | The registration stream emits an error. Repeats are suppressed until a valid registration or an account change. |
| `notification_unregistration_stream` | Direct | The unregistration stream emits an error. |
| `notification_registration_repeated_failure` | Direct | Registration synchronization throws after the configured retry threshold. Includes `code` and `retry_count`. Reported once until a successful sync or user reset. |
| `apns_availability` | Direct | Checking the Apple push token throws. Repeats are suppressed until a token is available. |
| `sync_announcement_topic` | Direct | Joining, leaving or persisting an announcement topic fails. Repeats are suppressed until reconciliation or account change. |
| `remove_announcement_topic` | Direct | Unsubscribing or clearing the saved topic during cleanup throws. |
| `remove_registration` | Direct | Deleting the installation’s registration document throws. |
| `unregister_fcm` | Direct | Unregistering from FCM during current registration removal throws. |
| `unregister_previous_user` | Direct | Unregistering after an authentication change without deleting the device document throws. |
| `Getting notification settings failed` | Filtered | Reading or parsing saved notification preferences throws. |
| `Refreshing notification settings failed` | Filtered | Refreshing locale, timezone or related settings throws in the outer refresh operation. |
| `Writing notification settings failed` | Filtered | Persisting notification preferences throws. |
| `Fetching announcements failed` | Filtered | Reading the latest announcements for history throws. |
| `Fetching daily summaries failed` | Filtered | Reading the user’s recent daily summaries throws. |
| `Fetching support replies failed` | Filtered | Reading the user’s recent support replies throws. |
| `Deleting daily summary failed` | Filtered | Deleting a summary from history throws. |
| `Deleting the support reply failed` | Filtered | Deleting a reply from history throws. |

## Support and administration

[Account actions](../lib/screens/account/account_controller.dart) · [Announcement results](../lib/models/notification/announcement.dart) · [Firebase operations](../lib/services/firebase_service.dart)

### Analytics

| Event | Parameters | Trigger |
| --- | --- | --- |
| `contact_form_opened` | — | The user requests the contact sheet. |
| `contact_message_sent` | — | The contact message write succeeds. |
| `contact_message_failed` | — | The contact message write returns failure. |
| `message_replied` | — | The admin reply callable returns a parsed reply. Push delivery is tracked separately by the backend. |
| `message_deleted` | — | The admin deletes a contact message successfully. |
| `announcement_published` | `result` | The publish response contains push statuses. The result is `published` when both language pushes are accepted or `pushUnconfirmed` otherwise. An unconfirmed publication emits no success event. |
| `announcement_deleted` | — | The admin deletes the published announcement document successfully. |

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `Writing contact message failed` | Filtered | Creating a contact message throws. |
| `Listening to contact messages failed` | Filtered | Streaming or parsing the admin contact list throws. |
| `Saving the support reply failed` | Filtered | Submitting or parsing a support reply throws. |
| `Deleting contact message failed` | Filtered | Removing a contact message throws. |
| `listen_announcements` | Filtered | The live admin announcement stream or its mapping fails. |
| `Publishing announcement failed` | Filtered | The announcement callable or its result parsing throws. |
| `Deleting announcement failed` | Filtered | Deleting the announcement document throws. |

## Device information and documents

These utilities only send handled error reports. [Device info](../lib/util/device_info.dart) · [App version](../lib/util/app_version.dart) · [Timezone](../lib/util/timezone.dart) · [Document launcher](../lib/util/document.dart)

### Non-fatal Crashlytics reports

| Reason | Reporting | Trigger |
| --- | --- | --- |
| `app_version` | Direct | The platform package metadata lookup throws. |
| `device_info` | Direct | The device or browser metadata lookup throws. |
| `timezone` | Direct | Reading or resolving the device timezone throws. The saved or default location is used. |
| `open_document` | Direct | The in-app browser returns false when asked to open a localized document. |
| `document` | Direct | Launching the localized document throws an exception. |
