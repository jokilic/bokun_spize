/**
 * Scheduled notification delivery pipeline
 *
 * Flow for each notification type:
 * 1 Query indexed settings documents whose next occurrence is due
 * 2 Reserve each occurrence and advance its schedule in one transaction
 * 3 Load active device registrations and group them by locale
 * 4 Send platform-specific FCM messages in supported batch sizes
 * 5 Persist delivery results and remove registrations confirmed as invalid
 *
 * The reservation happens before external delivery so overlapping executions
 * cannot send the same logical occurrence twice
 */

import {
  DocumentData,
  DocumentReference,
  Firestore,
  QueryDocumentSnapshot,
  Timestamp,
} from "firebase-admin/firestore";
import {
  FidMulticastMessage,
  Messaging,
} from "firebase-admin/messaging";
import * as logger from "firebase-functions/logger";

import {ACCOUNT_DELETION_JOBS} from "./account-deletion";
import {
  DEVICE_ACTIVE_DAYS,
  DUE_QUERY_LIMIT,
  FCM_MULTICAST_LIMIT,
  getNotificationDefinitionForSettings,
  getSupportedLocale,
  NOTIFICATION_DEFINITIONS,
  NOTIFICATION_TYPES,
  NotificationDefinition,
  NotificationCopy,
  SupportedLocale,
} from "./notification-config";
import {
  buildAndStoreDailySummary,
  getDailySummaryPeriod,
} from "./daily-summary";
import {
  getDate,
  getDispatchId,
  getLocalDayBounds,
  getNextOccurrence,
  isNotificationDue,
} from "./scheduling";
import {getValidTimezone} from "./timezone";

/** Reason a reserved notification is completed without contacting FCM */
export type DispatchSkipReason = "weight_recorded" | "stale";

/** Immutable context created when a due occurrence is successfully reserved */
export interface ReservedDispatch {
  /** User preference document containing schedule state */
  settingsReference: DocumentReference<DocumentData>;

  /** Server-only idempotency and delivery audit document */
  dispatchReference: DocumentReference<DocumentData>;

  /** Behavior and field mapping for this notification type */
  definition: NotificationDefinition;

  /** Localized copy that may be replaced by a generated daily summary */
  copy: Record<SupportedLocale, NotificationCopy>;

  /** Owning Firebase Authentication user ID used only in structured logs */
  userId: string;

  /** Timezone captured while the occurrence is reserved */
  timezone: string;

  /** Settings locale used when a device does not provide a supported locale */
  defaultLocale: SupportedLocale;

  /** Stable type and local-date key shared by Firestore and the FCM payload */
  idempotencyKey: string;

  /** Optional reason this occurrence was reserved but should not be delivered */
  skipReason: DispatchSkipReason | null;

  /** Common timestamp used for message metadata and active-device filtering */
  reservedAt: Date;

  /** Scheduled instant used to preserve the reminder's original expiration */
  scheduledAt: Date;
}

/** Active Firebase Installation ID together with its Firestore document */
export interface DeviceRegistration {
  /** Document reference retained so invalid registrations can be deleted safely */
  reference: DocumentReference<DocumentData>;
  fid: string;
  locale: SupportedLocale;
}

/** Aggregate result from one user delivery across locales and FCM chunks */
export interface DeliveryResult {
  failureCount: number;

  /** Bounded identifier-free diagnostics retained for failed FCM recipients */
  failureDetails: DeliveryFailureDetail[];

  /** Documents whose FIDs FCM explicitly reports as unregistered */
  invalidDevices: DeviceRegistration[];
}

/** Counts delivery activity across one scheduler invocation */
export interface NotificationDispatchActivity {
  attemptedDeviceDeliveries: number;
  failedDeviceDeliveries: number;
  failedDispatches: number;
  failedDeviceCleanups: number;
  failedQueries: number;
}

/** Starts an empty set of notification dispatch counts */
export function createNotificationDispatchActivity(): NotificationDispatchActivity {
  return {
    attemptedDeviceDeliveries: 0,
    failedDeviceDeliveries: 0,
    failedDispatches: 0,
    failedDeviceCleanups: 0,
    failedQueries: 0,
  };
}

/** Source and sanitized FCM error retained for one failed device */
export interface DeliveryFailureDetail {
  deviceId: string;
  source: "fcm_response" | "multicast_request";
  code: string;
  message: string;
}

/** Maximum failure records stored on one dispatch document */
export const DELIVERY_FAILURE_DETAIL_LIMIT = 5;

/** Maximum stored length for one sanitized FCM error message */
export const DELIVERY_FAILURE_MESSAGE_LIMIT = 500;

/** Queries only indexed timestamps that are due for one notification type */
export async function getDueSettings(
  firestore: Firestore,
  definition: NotificationDefinition,
  now: Date,
): Promise<QueryDocumentSnapshot<DocumentData>[]> {
  // This collection-group query reads preferences below every user without reading user documents
  const snapshot = await firestore
    .collectionGroup("notificationSettings")

    // Enabled and due fields match the composite indexes in firestore.indexes.json
    .where(definition.enabledField, "==", true)
    .where(definition.nextAtField, "<=", Timestamp.fromDate(now))

    // Oldest overdue occurrences are processed first when the query reaches its limit
    .orderBy(definition.nextAtField, "asc")
    .limit(DUE_QUERY_LIMIT)
    .get();

  return snapshot.docs;
}

/** Returns the owning user document for a notification settings reference */
export function getUserReference(
  settingsReference: DocumentReference<DocumentData>,
): DocumentReference<DocumentData> {
  // Expected path is users/{uid}/notificationSettings/preferences
  const userReference = settingsReference.parent.parent;

  // Fail closed if this helper is ever called with an unrelated collection path
  if (userReference === null || userReference.parent.id !== "users") {
    throw new Error(`Unexpected notification settings path: ${settingsReference.path}`);
  }

  return userReference;
}

/** Builds the bounded query used to detect a weight entry on one local day */
export function getLocalDateWeightQuery(
  userReference: DocumentReference<DocumentData>,
  localDateReference: Date,
  timezone: string,
) {
  const bounds = getLocalDayBounds(localDateReference, timezone);

  // The range is evaluated in UTC but represents exactly one local day, including DST days
  return userReference
    .collection("weightTracks")
    .where("dateTime", ">=", Timestamp.fromDate(bounds.start))
    .where("dateTime", "<", Timestamp.fromDate(bounds.end))
    .orderBy("dateTime", "desc")
    .limit(1);
}

/** Checks weight state immediately before FCM delivery to narrow dispatch races */
export async function hasWeightForReservedLocalDate(
  dispatch: ReservedDispatch,
): Promise<boolean> {
  if (!dispatch.definition.skipWhenWeightRecorded) {
    return false;
  }

  const userReference = getUserReference(dispatch.settingsReference);
  const snapshot = await getLocalDateWeightQuery(
    userReference,
    dispatch.scheduledAt,
    dispatch.timezone,
  ).get();

  return !snapshot.empty;
}

/** Reserves and advances a due occurrence in one transaction */
export async function reserveDueNotification(
  firestore: Firestore,
  settingsReference: DocumentReference<DocumentData>,
  definition: NotificationDefinition,
  now: Date,
): Promise<ReservedDispatch | null> {
  // Revalidate and reserve inside the transaction because the due query may become stale
  return firestore.runTransaction(async (transaction) => {
    const settingsSnapshot = await transaction.get(settingsReference);
    const settings = settingsSnapshot.data();

    // Another invocation may already have advanced or disabled this schedule
    if (settings === undefined || !isNotificationDue(settings, definition, now)) {
      return null;
    }

    const scheduledDefinition = getNotificationDefinitionForSettings(
      definition,
      settings,
    );
    const scheduledAt = getDate(settings[scheduledDefinition.nextAtField]);

    // Malformed timestamps are ignored rather than risking an invalid reservation
    if (scheduledAt === null) {
      return null;
    }

    const timezone = getValidTimezone(settings.timezone);
    const userReference = getUserReference(settingsReference);
    const deletionReference = firestore.collection(ACCOUNT_DELETION_JOBS).doc(userReference.id);
    if ((await transaction.get(deletionReference)).exists) {
      return null;
    }
    const nextAt = getNextOccurrence(now, timezone, scheduledDefinition);

    // One document per logical occurrence acts as the durable idempotency record
    const idempotencyKey = getDispatchId(scheduledDefinition, scheduledAt, timezone);
    const dispatchReference = userReference.collection("notificationDispatches").doc(idempotencyKey);
    const dispatchSnapshot = await transaction.get(dispatchReference);

    // Existing documents mean this logical occurrence was already claimed
    if (dispatchSnapshot.exists) {
      // Preference or timezone changes can recreate a same-day due time after dispatch
      transaction.update(settingsReference, {
        [scheduledDefinition.nextAtField]: Timestamp.fromDate(nextAt),
      });
      return null;
    }

    const isStale = now.getTime() >= scheduledAt.getTime() + scheduledDefinition.ttlSeconds * 1000;
    const weightSnapshot = scheduledDefinition.skipWhenWeightRecorded && !isStale ? await transaction.get(
      getLocalDateWeightQuery(userReference, scheduledAt, timezone),
    ) : null;
    const skipReason: DispatchSkipReason | null = isStale
      ? "stale"
      : weightSnapshot !== null && !weightSnapshot.empty
        ? "weight_recorded"
        : null;

    // Create fails on duplicate IDs while the transaction retries on concurrent settings changes
    transaction.create(dispatchReference, {
      status: skipReason === null ? "reserved" : `skipped_${skipReason}`,
      ...(skipReason === null ? {} : {
        skipReason,
        completedAt: Timestamp.fromDate(now),
      }),
    });

    // Advance immediately so the next scheduler run does not repeatedly select this occurrence
    transaction.update(settingsReference, {
      [scheduledDefinition.nextAtField]: Timestamp.fromDate(nextAt),
    });

    return {
      settingsReference,
      dispatchReference,
      definition: scheduledDefinition,
      copy: scheduledDefinition.copy,
      userId: userReference.id,
      timezone,
      defaultLocale: getSupportedLocale(settings.locale),
      idempotencyKey,
      skipReason,
      reservedAt: now,
      scheduledAt,
    };
  });
}

/** Loads every active registration for the reserved user */
export async function getActiveDevices(
  dispatch: ReservedDispatch,
): Promise<DeviceRegistration[]> {
  return getActiveNotificationDevices(
    getUserReference(dispatch.settingsReference),
    dispatch.reservedAt,
    dispatch.defaultLocale,
  );
}

/** Use the same activity window for delivery and cleanup */
export function deviceActivityCutoff(now: Date): Timestamp {
  return Timestamp.fromMillis(now.getTime() - DEVICE_ACTIVE_DAYS * 24 * 60 * 60 * 1000);
}

/** Remove one bounded page of stale registrations, preserving concurrent refreshes */
export async function removeExpiredDevices(firestore: Firestore, now: Date): Promise<void> {
  const expired = await firestore.collectionGroup("notificationDevices")
    .where("lastActiveAt", "<", deviceActivityCutoff(now))
    .orderBy("lastActiveAt", "asc")
    .limit(DUE_QUERY_LIMIT)
    .select()
    .get();

  const results = await Promise.allSettled(expired.docs.map((device) =>
    device.ref.delete({lastUpdateTime: device.updateTime}),
  ));
  const failures = results.filter((result) => result.status === "rejected");
  if (failures.length > 0) {
    logger.warn("Expired registrations changed or could not be removed", {count: failures.length});
  }
}

/** Loads current registrations for both scheduled and on-demand notifications */
export async function getActiveNotificationDevices(
  userReference: DocumentReference<DocumentData>,
  now: Date,
  defaultLocale: SupportedLocale,
): Promise<DeviceRegistration[]> {
  // Exclude expired devices even when cleanup has a backlog
  const snapshot = await userReference
    .collection("notificationDevices")
    .where("lastActiveAt", ">=", deviceActivityCutoff(now))
    .orderBy("lastActiveAt", "desc")
    .get();

  // Convert valid snapshots before collapsing registrations reused after an app reinstall
  const devices = snapshot.docs.flatMap((document) => {
    const data = document.data();

    // Ignore malformed registrations without exposing or attempting an empty FID
    if (typeof data.fid !== "string" || data.fid.length === 0) {
      return [];
    }

    return [{
      reference: document.ref,
      fid: data.fid,

      // Device locale is more current and specific than the settings fallback
      locale: getSupportedLocale(data.locale ?? defaultLocale),
    }];
  });

  return deduplicateDevices(devices);
}

/** Keeps the newest document for each direct-send registration */
export function deduplicateDevices(
  devices: DeviceRegistration[],
): DeviceRegistration[] {
  const registrations = new Set<string>();

  // Active-device queries are newest first so the retained metadata is current
  return devices.filter((device) => {
    if (registrations.has(device.fid)) {
      return false;
    }

    registrations.add(device.fid);
    return true;
  });
}

/** Groups registrations so each device receives copy in its current locale */
export function groupDevicesByLocale(
  devices: DeviceRegistration[],
): Map<SupportedLocale, DeviceRegistration[]> {
  const groups = new Map<SupportedLocale, DeviceRegistration[]>();

  // A multicast request uses one payload so different locale copy needs separate groups
  for (const device of devices) {
    const group = groups.get(device.locale) ?? [];
    group.push(device);
    groups.set(device.locale, group);
  }

  return groups;
}

/** Splits registrations into the maximum size supported by FCM multicast */
export function chunkDevices(devices: DeviceRegistration[]): DeviceRegistration[][] {
  const chunks: DeviceRegistration[][] = [];

  // Preserve registration order because FCM responses use matching array indexes
  for (let index = 0; index < devices.length; index += FCM_MULTICAST_LIMIT) {
    chunks.push(devices.slice(index, index + FCM_MULTICAST_LIMIT));
  }

  return chunks;
}

/** Reads a stable Firebase error code without assuming a specific error class */
export function getDeliveryErrorCode(error: unknown): string {
  if (
    typeof error === "object" &&
    error !== null &&
    "code" in error &&
    typeof error.code === "string"
  ) {
    return error.code;
  }

  return "unknown";
}

/** Removes known registration IDs from a diagnostic before truncating it */
export function getSanitizedDeliveryMessage(
  error: unknown,
  devices: readonly DeviceRegistration[],
  fallback: string,
  maximumLength: number,
): string {
  let message = error instanceof Error ? error.message : fallback;
  for (const {fid} of devices) {
    if (fid.length > 0) {
      message = message.split(fid).join("[redacted]");
    }
  }
  return message.slice(0, maximumLength);
}

/** Creates bounded diagnostics without persisting the Firebase Installation ID */
export function createDeliveryFailureDetail(
  device: DeviceRegistration,
  error: unknown,
  source: DeliveryFailureDetail["source"],
  message = getSanitizedDeliveryMessage(error, [device], "Unknown FCM delivery error", DELIVERY_FAILURE_MESSAGE_LIMIT),
): DeliveryFailureDetail {
  return {
    deviceId: device.reference.id,
    source,
    code: getDeliveryErrorCode(error),
    message,
  };
}

/** Adds one diagnostic while keeping the dispatch document size bounded */
export function recordDeliveryFailure(
  result: DeliveryResult,
  device: DeviceRegistration | undefined,
  error: unknown,
  source: DeliveryFailureDetail["source"],
  message?: string,
): void {
  if (
    device === undefined ||
    result.failureDetails.length >= DELIVERY_FAILURE_DETAIL_LIMIT
  ) {
    return;
  }

  result.failureDetails.push(
    createDeliveryFailureDetail(device, error, source, message),
  );
}

/** Builds a platform-specific alert with expiration and collapse metadata */
export function buildMulticastMessage(
  dispatch: ReservedDispatch,
  locale: SupportedLocale,
  devices: DeviceRegistration[],
): FidMulticastMessage {
  const {definition} = dispatch;
  const copy = dispatch.copy[locale];
  // Preserve the original useful window when a scheduler run starts slightly late
  const expiration = Math.floor(dispatch.scheduledAt.getTime() / 1000) + definition.ttlSeconds;
  const remainingTtlSeconds = Math.max(
    1,
    expiration - Math.floor(dispatch.reservedAt.getTime() / 1000),
  );

  const data = {
    type: definition.type,
    route: definition.route,
    sentAt: dispatch.reservedAt.toISOString(),
    idempotencyKey: dispatch.idempotencyKey,
  };

  return {
    // Preserves response order so FCM failures map back to device documents
    fids: devices.map((device) => device.fid),
    notification: {
      title: copy.title,
      body: copy.body,
    },

    // Flutter reads these string values when a message is opened
    data,

    // High transport priority delivers reminders promptly while TTL and collapse discard stale copies
    android: {
      priority: "high",
      ttl: remainingTtlSeconds * 1000,
      collapseKey: definition.type,
      notification: {
        channelId: definition.androidChannelId,
        color: definition.androidColor,
        priority: "high",
        tag: definition.type,
      },
    },

    // Alert push type and priority 10 are required for an immediate visible APNs notification
    apns: {
      headers: {
        "apns-push-type": "alert",
        "apns-priority": "10",
        "apns-expiration": String(expiration),
        "apns-collapse-id": definition.type,
      },
      payload: {
        aps: {
          sound: "default",
          threadId: definition.type,
        },
      },
    },

    // Web registrations receive equivalent urgency, expiration and replacement behavior
    webpush: {
      headers: {
        TTL: String(remainingTtlSeconds),
        Urgency: "high",
      },
      notification: {
        tag: definition.type,
      },
    },
  };
}

/** Sends one locale group and maps FID failures back to device documents */
export async function sendDeviceGroup(
  messaging: Messaging,
  dispatch: ReservedDispatch,
  locale: SupportedLocale,
  devices: DeviceRegistration[],
): Promise<DeliveryResult> {
  const result: DeliveryResult = {
    failureCount: 0,
    failureDetails: [],
    invalidDevices: [],
  };

  // Each chunk stays within the 500-recipient Firebase Admin API limit
  for (const chunk of chunkDevices(devices)) {
    try {
      const response = await messaging.sendEachForMulticast(
        buildMulticastMessage(dispatch, locale, chunk),
      );
      result.failureCount += response.failureCount;

      // Maps each FCM result to the corresponding registration
      response.responses.forEach((sendResponse, index) => {
        const device = chunk[index];

        if (!sendResponse.success) {
          recordDeliveryFailure(
            result,
            device,
            sendResponse.error,
            "fcm_response",
          );
        }

        if (
          device !== undefined &&
          sendResponse.error?.code === "messaging/installation-id-not-registered"
        ) {
          // Only definitive unregistered-FID errors are safe to delete automatically
          result.invalidDevices.push(device);
        }
      });
    } catch (error) {
      // A request-level failure counts the entire chunk but later chunks still continue
      result.failureCount += chunk.length;

      const message = getSanitizedDeliveryMessage(error, chunk, "Unknown FCM delivery error", DELIVERY_FAILURE_MESSAGE_LIMIT);

      // Reuse the message with every registration ID removed for the shared failure
      chunk.forEach((device) => {
        recordDeliveryFailure(
          result,
          device,
          error,
          "multicast_request",
          message,
        );
      });

      logger.write({
        severity: "ERROR",
        message: "FCM multicast request failed",
        errorCode: getDeliveryErrorCode(error),
        detail: message,
        userId: dispatch.userId,
        type: dispatch.definition.type,
        locale,
        deviceCount: chunk.length,
      });
    }
  }

  return result;
}

/** Sends all locale groups while preserving results from successful groups */
export async function sendReservedNotification(
  messaging: Messaging,
  dispatch: ReservedDispatch,
  devices: DeviceRegistration[],
): Promise<DeliveryResult> {
  const total: DeliveryResult = {
    failureCount: 0,
    failureDetails: [],
    invalidDevices: [],
  };

  // A failed locale group does not prevent delivery to devices in another locale
  for (const [locale, group] of groupDevicesByLocale(devices)) {
    const result = await sendDeviceGroup(messaging, dispatch, locale, group);
    total.failureCount += result.failureCount;
    total.failureDetails.push(
      ...result.failureDetails.slice(
        0,
        DELIVERY_FAILURE_DETAIL_LIMIT - total.failureDetails.length,
      ),
    );
    total.invalidDevices.push(...result.invalidDevices);
  }

  return total;
}

/** Removes a rejected FID only if the device has not refreshed its registration */
export async function deleteUnregisteredDevice(device: DeviceRegistration): Promise<void> {
  await device.reference.firestore.runTransaction(async (transaction) => {
    const current = await transaction.get(device.reference);
    if (current.get("fid") === device.fid) {
      transaction.delete(device.reference);
    }
  });
}

/** Deletes registrations that FCM confirms are no longer valid */
export async function deleteInvalidDevices(
  devices: DeviceRegistration[],
): Promise<number> {
  // Deletes invalid devices independently so one failure does not stop cleanup
  const deletions = await Promise.allSettled(
    devices.map(deleteUnregisteredDevice),
  );

  // Logs document paths without exposing Firebase Installation IDs
  let failureCount = 0;
  deletions.forEach((deletion, index) => {
    if (deletion.status === "rejected") {
      failureCount += 1;
      logger.write({
        severity: "ERROR",
        message: "Deleting an invalid notification device failed",
        errorCode: getDeliveryErrorCode(deletion.reason),
        devicePath: devices[index]?.reference.path,
      });
    }
  });
  return failureCount;
}

/** Records aggregate delivery results on the idempotency document */
export async function completeDispatch(
  dispatch: ReservedDispatch,
  result: DeliveryResult,
  deviceCount: number,
): Promise<void> {
  // The dispatch document provides a server-only audit trail without storing FIDs
  await dispatch.dispatchReference.update({
    status: result.failureCount === 0 ? "completed" : "completed_with_failures",
    completedAt: Timestamp.now(),
    deviceCount,
    failureCount: result.failureCount,
    ...(result.failureCount === 0 ? {} : {
      failureDetails: result.failureDetails,
    }),
  });
}

/** Completes a reservation that became unnecessary before FCM delivery */
export async function completeSkippedDispatch(
  dispatch: ReservedDispatch,
  skipReason: DispatchSkipReason,
): Promise<void> {
  await dispatch.dispatchReference.update({
    status: `skipped_${skipReason}`,
    skipReason,
    completedAt: Timestamp.now(),
  });
}

/** Processes one due settings document without exposing failures to other users */
export async function processDueSettings(
  firestore: Firestore,
  messaging: Messaging,
  settingsDocument: QueryDocumentSnapshot<DocumentData>,
  definition: NotificationDefinition,
  now: Date,
  activity = createNotificationDispatchActivity(),
): Promise<void> {
  let stage = "reserve";
  let dispatch: ReservedDispatch | null = null;
  let devices: DeviceRegistration[] = [];

  try {
    dispatch = await reserveDueNotification(firestore, settingsDocument.ref, definition, now);

    // Another invocation may own the occurrence or the reservation may already be skipped
    if (dispatch === null || dispatch.skipReason !== null) {
      return;
    }

    stage = "load_devices";
    devices = await getActiveDevices(dispatch);

    stage = "check_recorded_weight";
    // Recheck after device loading so entries committed near dispatch suppress the reminder
    if (await hasWeightForReservedLocalDate(dispatch)) {
      stage = "record_skip";
      await completeSkippedDispatch(dispatch, "weight_recorded");
      return;
    }

    if (dispatch.definition.type === "dailySummary") {
      stage = "generate_summary";
      const userReference = getUserReference(dispatch.settingsReference);
      const period = getDailySummaryPeriod(
        dispatch.scheduledAt,
        dispatch.timezone,
      );
      const notification = await buildAndStoreDailySummary(
        userReference,
        period,
      );
      if (notification === null) {
        return;
      }

      // Generated bodies replace fallback copy while titles remain source-controlled
      dispatch.copy = {
        en: {
          ...dispatch.copy.en,
          body: notification.en,
        },
        hr: {
          ...dispatch.copy.hr,
          body: notification.hr,
        },
      };
    }

    stage = "send";
    if ((await firestore.collection(ACCOUNT_DELETION_JOBS).doc(dispatch.userId).get()).exists) {
      return;
    }
    activity.attemptedDeviceDeliveries += devices.length;
    const result = await sendReservedNotification(messaging, dispatch, devices);
    activity.failedDeviceDeliveries += result.failureCount;

    // Record the outcome before cleaning invalid devices so cleanup cannot hide delivery success
    stage = "record_outcome";
    await completeDispatch(dispatch, result, devices.length);
    stage = "clean_up_devices";
    const failedDeviceCleanups = await deleteInvalidDevices(result.invalidDevices);
    activity.failedDeviceCleanups += failedDeviceCleanups;
  } catch (error) {
    activity.failedDispatches += 1;
    logger.write({
      severity: "ERROR",
      message: "Notification dispatch failed for one user",
      stage,
      errorCode: getDeliveryErrorCode(error),
      errorType: error instanceof Error ? error.name : "unknown",
      settingsPath: settingsDocument.ref.path,
      type: definition.type,
    });

    if (dispatch !== null) {
      try {
        await dispatch.dispatchReference.update({
          status: "failed",
          completedAt: Timestamp.now(),
          error: getSanitizedDeliveryMessage(error, devices, "Unknown delivery error", 1000),
        });
      } catch (writeError) {
        logger.write({
          severity: "ERROR",
          message: "Recording notification dispatch failure failed",
          errorCode: getDeliveryErrorCode(writeError),
          type: definition.type,
          settingsPath: settingsDocument.ref.path,
        });
        throw writeError;
      }
    }
    throw error;
  }
}

/** Processes one indexed due query and isolates each user's dispatch failures */
export async function dispatchNotificationType(
  firestore: Firestore,
  messaging: Messaging,
  definition: NotificationDefinition,
  now: Date,
  activity = createNotificationDispatchActivity(),
): Promise<void> {
  const dueSettings = await getDueSettings(firestore, definition, now);

  await Promise.allSettled(
    dueSettings.map((settingsDocument) => processDueSettings(
      firestore,
      messaging,
      settingsDocument,
      definition,
      now,
      activity,
    )),
  );
}

/** Dispatches every supported due notification type */
export async function dispatchDueNotifications(
  firestore: Firestore,
  messaging: Messaging,
  now: Date,
): Promise<void> {
  const activity = createNotificationDispatchActivity();

  // Maintenance must not prevent current notifications from being dispatched
  const cleanup = removeExpiredDevices(firestore, now).catch((error) => {
    logger.error("Expired device query failed", {errorCode: getDeliveryErrorCode(error)});
  });

  // Processes notification types independently
  const outcomes = await Promise.allSettled(
    NOTIFICATION_TYPES.map((type) => dispatchNotificationType(
      firestore,
      messaging,
      NOTIFICATION_DEFINITIONS[type],
      now,
      activity,
    )),
  );

  await cleanup;

  // Reports query failures without masking successful notification types
  outcomes.forEach((outcome, index) => {
    if (outcome.status === "rejected") {
      activity.failedQueries += 1;
      logger.write({
        severity: "ERROR",
        message: "Notification due query failed",
        errorCode: getDeliveryErrorCode(outcome.reason),
        errorType: outcome.reason instanceof Error ? outcome.reason.name : "unknown",
        type: NOTIFICATION_TYPES[index],
      });
    }
  });

  if (
    activity.failedDeviceDeliveries > 0 ||
    activity.failedDispatches > 0 ||
    activity.failedDeviceCleanups > 0 ||
    activity.failedQueries > 0
  ) {
    logger.warn("Notification dispatch run completed with failures", {...activity});
  }
}
