# Firebase Cloud Messaging setup

The app uses Firebase Cloud Messaging for every user-visible system notification. It does not schedule local notifications.

## Firebase and Apple configuration

1. Open the `bokun-spize` project in Google Cloud Console and verify that **Firebase Cloud Messaging API (V1)** is enabled
2. In Apple Developer, create an APNs authentication key with the **Apple Push Notifications service (APNs)** capability and securely download the `.p8` file
3. In Firebase Console, open **Project settings → Cloud Messaging → Apple app configuration** for `com.josipkilic.bokunspize`
4. Upload the `.p8` file and enter its key ID and Apple team ID (`QDS42PXGRU`)
5. Keep the APNs key outside source control and the application bundle

The Xcode project enables **Push Notifications**. Firebase method swizzling is explicitly enabled through `FirebaseAppDelegateProxyEnabled` in `Info.plist`. Do not disable it unless APNs token forwarding is implemented in `AppDelegate`.

FID registration is explicitly enabled through `FirebaseMessagingInstallationIdEnabled` in the iOS `Info.plist` and `firebase_messaging_installation_id_enabled` in the Android application manifest.

## Android channels

Server payloads must use one of these stable `android.notification.channel_id` values:

| Channel ID | Purpose | Importance |
| --- | --- | --- |
| `reminders` | Weigh-in and activity reminders | High |
| `daily_summaries` | Previous-day and progress summaries | Default |
| `support_replies` | Replies to contact messages | Default |
| `announcements` | Product announcements and fallback notifications | Default |

Android uses `announcements` when a payload does not specify a channel. The app creates all channels before Firebase processes messages and requests `POST_NOTIFICATIONS` through `FirebaseMessaging.requestPermission()` only after the user presses **Allow notifications** in Account → Notifications.

## iOS authorization

The app requests alert, badge and sound authorization only after the user presses **Allow notifications**. Firebase can return `authorized`, `denied`, `deniedPermanently`, `notDetermined` or `provisional`; callers preserve these states instead of reducing them to a Boolean. iOS presents foreground alerts, badges and sounds. Android intentionally does not present notifications while the app is in the foreground.

## Notification preferences

Client-managed preferences are stored at `users/{uid}/notificationSettings/preferences`. Firestore rules restrict access to the owning user, reject unexpected fields and prevent clients from writing server-managed scheduling timestamps.

The `syncNotificationSchedule` Cloud Function calculates the next delivery timestamp when a reminder is enabled or its time or timezone changes. Weigh reminders default to 09:00 local time and use `weighReminderTime`. Daily summaries default to 08:00 local time and use `dailySummaryTime`. Both are Firestore timestamps interpreted as wall-clock values in the saved account timezone. Opening notification settings refreshes that timezone from the device and preserves the selected hour and minute. The mobile client does not schedule local notifications.

The `dispatchScheduledNotifications` Cloud Function runs every 10 minutes. It queries the indexed `nextWeighReminderAt` and `nextDailySummaryAt` collection-group timestamps rather than scanning users. Before sending, it creates a document in `users/{uid}/notificationDispatches` and advances the next occurrence in one Firestore transaction. Every occurrence uses `{type}_{localDay}_{HH-mm}` as its document ID. Including the local time allows a changed reminder or summary time to produce another occurrence later on the same day while retries of the same occurrence remain idempotent. Dispatch documents are server-only and removed by the account deletion job.

### Daily meal summary

At the scheduled time, the dispatcher queries complete meal documents from the previous calendar day in the saved account timezone. Gemini analyzes the full records and generates a short qualitative summary in English and Croatian. The localized notification bodies are stored directly as `notification.en` and `notification.hr`, together with the summary date and timezone, at `users/{uid}/notificationDailySummaries/{yyyy-MM-dd_HH-mm}`. Localized titles come from the source-controlled notification definitions when the summary is sent to each device. Meal counts and nutrition totals are not aggregated or stored in the summary.

### Support replies

The admin-only `replyToContactMessage` callable records one reply per contact message. It stores the text and sending time at `users/{uid}/notificationSupportReplies/{contactMessageId}` and keeps the replying admin and push status on the original contact message. The reply is visible in notification history as soon as it is saved, including for users without active push registrations. Repeating the callable returns the saved reply without resending the push.

FCM sends a generic alert to the account's active devices using the `support_replies` Android channel and APNs thread. Tapping the alert opens Account. FCM acceptance indicates that the provider accepted the push request.

Server-side generation uses Vertex AI with the Cloud Function's Application Default Credentials. [Remote Config](ai-remote-config.md) selects the active model. Model IDs, system instructions, and response schemas for meal generation and daily summaries are source-controlled in the backend. The Google Cloud project must have the Vertex AI API enabled, and the function runtime service account must have permission to generate model content.

For weigh reminders, the reservation checks `users/{uid}/weightTracks` within the UTC bounds of the due local calendar day. A matching entry records a `skipped_weight_recorded` dispatch and advances the next occurrence without contacting FCM. The dispatcher repeats this check immediately before sending to cover entries committed while active devices are being loaded. An entry committed after the final check can race with an FCM request that has already started; every active device then receives the same logical reminder and idempotency key. This is the only unavoidable near-dispatch race because an accepted FCM request cannot be recalled.

Each reminder expires relative to its scheduled due time, not the scheduler's execution time. Occurrences already outside their useful TTL are recorded as `skipped_stale`, while slightly delayed sends receive only the remaining TTL. Android, APNs and WebPush use the stable notification type as their collapse identifier, so one pending weigh reminder replaces another for the same device.

Occurrence calculation uses the IANA rules for the saved account timezone, with `Europe/Zagreb` as the fallback, so the configured local delivery hour remains stable across daylight-saving changes. Nonexistent spring-forward wall times move to the next valid instant and ambiguous fall-back wall times resolve to one occurrence for that local date. Each user is isolated during processing, so one failed query or FCM request does not stop delivery for other users.

The debug build signs with the development APNs environment. Profile and release builds sign with the production APNs environment.

## Per-device registrations

After notification permission is granted, each signed-in installation writes one document at `users/{uid}/notificationDevices/{deviceId}`. The device ID is a random installation UUID persisted in shared preferences and is deliberately unrelated to the Firebase Installation ID (FID). A registration change therefore updates the existing installation document instead of creating another active record.

Reinstalling the app or clearing simulator storage can replace the shared-preferences UUID while Firebase still reuses the same direct-send registration. The sender orders active documents by `lastActiveAt` and targets only the newest document for each FID, preventing duplicate delivery and duplicate failure records while older documents await scheduled cleanup.

Each document contains the current `fid`, `locale`, the device's IANA `timezone`, `appVersion`, `deviceInfo`, `createdAt` and `lastActiveAt`. `deviceInfo` is the device name reported by Android or iOS, or the browser user agent on web. The app refreshes the document after authentication, registration, permission, locale, preference and foreground-lifecycle changes. Failed synchronization is retried with a bounded backoff.

On logout, the app removes the document, leaves announcement topics and unregisters the FID before signing out. Unregistering prevents user-specific delivery even if an offline Firestore deletion has not reached the server yet. A later sign-in registers again and reuses the installation UUID.

The FID schema intentionally does not accept the deprecated `token` field. Deploy the updated Firestore rules and Functions before distributing the updated client. Existing token documents cannot be converted server-side and are ignored until the updated client registers and replaces its stable device document; old clients must update before they can refresh notification registration again.

Firestore rules allow an owner to get, create, update or delete only a UUID-addressed device document. Collection listing is denied, registration fields are allow-listed and `lastActiveAt` must resolve to the server request time.

## Announcement topics

Announcements use locale-specific `announcements_en` and `announcements_hr` topics. An authorized, signed-in installation subscribes only when `announcementsEnabled` is true. The client reconciles both known topics after startup, registration changes, authentication changes and preference changes so a locale switch cannot leave an old subscription active.

Admins publish from **Account → Announcements**. Enter a title and message in English and Croatian, then select **Submit**. Both sheets close and the Account screen calls `publishAnnouncement`. The callable requires App Check and a signed-in admin with no pending account deletion. It saves both translations under `announcement` in `announcements/{announcementId}` before sending each language to its own topic.

Published announcements appear in **Notification History** for signed-in users even if they have not enabled announcement pushes. A history entry opens the saved announcement in the app's current language. A push tap opens Account.

The Account snackbar reports success when FCM accepts both pushes. Acceptance does not confirm delivery to individual devices. A warning means the announcement was saved but at least one push or status update could not be confirmed. For example, a long message may fit in Firestore and exceed the FCM payload limit. If publication itself is unconfirmed, check the announcements list before submitting again. Each new submission generates a new ID.

The callable supports retrying with the same `announcementId`. Only languages marked `failed` are retried. The admin screen has no retry button. A timeout can leave a send `unconfirmed`, and an interrupted function or failed status write can leave it `sending`. Neither status triggers another broadcast because the original push may already have reached subscribers.

## Sender cleanup and retention

Trusted sender code must retain each FID's device-document reference while sending. Delete that document when FCM returns `messaging/installation-id-not-registered`. Delete it for `messaging/invalid-argument` only after the sender has independently validated the complete message payload; otherwise the payload itself may be invalid and healthy registrations must be kept. Handle other per-FID failures without aborting delivery to the user's remaining devices.

Failed scheduled dispatches store `failureCount` and a bounded `failureDetails` array on the dispatch document. Each detail contains the affected notification-device UUID, whether the error came from an individual FCM response or the multicast request, and the sanitized Firebase error code and message. FIDs are never persisted in dispatch diagnostics. At most 5 entries and 500 characters per message are retained. A `failureCount` greater than the number of stored details means additional failed recipients were omitted.

Dispatch status can be `reserved`, `completed`, `completed_with_failures`, `skipped_weight_recorded`, `skipped_stale` or `failed`. `reserved` is the in-progress state written before contacting FCM; every other value is a terminal delivery or skip outcome.

Never write a complete FID to application, function or crash logs. Use the device document path or a short irreversible digest when correlation is necessary.

Registrations expire 30 days after their latest successful client synchronization. Senders exclude expired devices immediately. Each scheduled run removes up to 100 expired registrations using the collection-group index on `notificationDevices.lastActiveAt`. A version check preserves devices refreshed during cleanup. Keep TTL disabled on `lastActiveAt` because it records activity time, not expiration time.

Account deletion removes `notificationDailySummaries`, `notificationSupportReplies`, and notification dispatch records as part of deleting the user's Firestore data.

## Data payload contract

Every actionable message uses these stable string fields in its FCM `data` payload:

| Field | Required | Supported values |
| --- | --- | --- |
| `type` | Yes | `weightReminder`, `dailySummary`, `announcement`, `supportReply` |
| `route` | Yes | `meals`, `weights`, `walks`, `account` |
| `sentAt` | Yes | An ISO-8601 timestamp |
| `idempotencyKey` | Scheduled notifications | A stable occurrence key `{type}_{localDay}_{HH-mm}` |

Unknown, missing or malformed values are ignored safely. Notification taps route to the matching primary application screen.

## Physical-device verification

1. Install and open a fresh build on a physical device, open Account → Notifications, press **Allow notifications** and respond to the system prompt
2. Read the `fid` from the installation's protected `notificationDevices` document using trusted tooling without adding it to logs
3. In Firebase Console, use **Messaging → Send test message** and target that FID
4. Verify foreground delivery on iOS and confirm Android stays silent while foregrounded
5. Verify delivery while the app is backgrounded and terminated on both platforms
6. On Android 13 or newer, repeat once after denying permission and once after granting it in system settings
7. On iOS, verify denied and provisional authorization states separately, using a clean install or device notification settings as needed

Console/APNs configuration and physical-device delivery cannot be verified from source control alone and must be completed for each Firebase and Apple environment.

## Functions deployment

Scheduled Functions require the Firebase project to use the **Blaze** pay-as-you-go plan. Before the first deployment, enable the **Cloud Scheduler API**, **Cloud Functions API**, **Cloud Build API**, **Artifact Registry API**, **Eventarc API**, **Pub/Sub API** and **Firebase Cloud Messaging API** for `bokun-spize`. The deployed Node.js service account needs Firestore read/write access and permission to send FCM messages. Application Default Credentials are supplied by the Functions runtime; do not add a service-account key or any Admin credential to the Flutter application.

Install and deploy from the repository root:

```sh
cd functions
npm install
npm run build
cd ..
firebase deploy --only firestore,functions
```

The first index deployment may take several minutes to finish. Wait until both `notificationSettings` collection-group indexes report **Enabled** before relying on the scheduled dispatcher.

For local unit and Firestore emulator coverage:

```sh
cd functions
npm run test:emulator
```

The emulator test starts two concurrent reservations against the same due occurrence and verifies that only one succeeds. Unit coverage also verifies due selection and Europe/Zagreb spring and autumn DST transitions. FCM calls are not made by the emulator test.
