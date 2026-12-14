/**
 * Cloud Functions entry point
 *
 * Account cleanup, meal processing, and notification scheduling
 */

import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {getFirestore, Timestamp} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {getStorage} from "firebase-admin/storage";
import * as logger from "firebase-functions/logger";
import {defineSecret, defineString} from "firebase-functions/params";
import {region} from "firebase-functions/v1";
import {onDocumentCreated, onDocumentWritten} from "firebase-functions/v2/firestore";
import {HttpsError, onCall, onRequest} from "firebase-functions/v2/https";
import {onSchedule} from "firebase-functions/v2/scheduler";

import {
  ACCOUNT_DELETION_JOBS,
  enqueueAccountDeletion,
  hasRecentAuthentication,
  processAccountDeletion,
} from "./account-deletion";
import {publishBilingualAnnouncement} from "./announcements";
import {dispatchDueNotifications} from "./dispatcher";
import {getBackendErrorMessage} from "./error-messages";
import {synchronizeNotificationSchedule} from "./schedule-sync";
import {DEFAULT_TIMEZONE} from "./timezone";
import {notifyAdminsOfSupportMessage} from "./support-message";
import {saveAndNotifySupportReply} from "./support-reply";
import {
  APP_STORAGE_BUCKET,
  getAIMealWeeklyLimit,
  hasFreeAIMealAttempt,
  isAIMealFreeWeeklyLimitEnabled,
  processCallableAIMeal,
} from "./meal-ai";
import {
  hasProductionSubscriptionAccess,
  isRevenueCatWebhookAuthenticated,
  revenueCatWebhookUserIds,
  syncSubscriptionAccess,
} from "./subscription-access";

export const revenueCatProjectId = defineString("REVENUECAT_PROJECT_ID", {default: ""});
export const revenueCatApiKey = defineSecret("REVENUECAT_API_KEY");
export const revenueCatWebhookSecret = defineSecret("REVENUECAT_WEBHOOK_SECRET");

// Use Application Default Credentials supplied by the Cloud Functions runtime
initializeApp();

/** Notifies active admin devices when a new contact message is saved */
export const notifyAdminsOnContactMessageCreated = onDocumentCreated(
  {
    document: "contactMessages/{messageId}",
    region: "europe-west1",
    timeoutSeconds: 120,
    retry: true,
  },
  async (event) => {
    if (event.data !== undefined) {
      await notifyAdminsOfSupportMessage(event.data.ref, getMessaging());
    }
  },
);

/** Lets an authenticated admin send one reply to the owner of a contact message */
export const replyToContactMessage = onCall(
  {region: "europe-west8", enforceAppCheck: true},
  async (request) => {
    const adminUid = request.auth?.uid;
    if (adminUid === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }

    return saveAndNotifySupportReply(getFirestore(), getMessaging(), adminUid, request.data);
  },
);

/** Publishes a new bilingual announcement or retries its rejected pushes */
export const publishAnnouncement = onCall(
  {region: "europe-west8", enforceAppCheck: true},
  async (request) => {
    const adminUid = request.auth?.uid;
    if (adminUid === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }

    return publishBilingualAnnouncement(getFirestore(), getMessaging(), adminUid, request.data);
  },
);

/** Queues cleanup when a Firebase Auth account is deleted directly */
export const cleanupDeletedUser = region("europe-west1")
  .runWith({
    timeoutSeconds: 540,
    memory: "256MB",
    failurePolicy: true,
  })
  .auth.user().onDelete(async (user) => {
    await enqueueAccountDeletion(getFirestore(), user.uid);
  });

/** Accepts a deletion request after client-side provider revocation */
export const requestAccountDeletion = onCall(
  {region: "europe-west8", enforceAppCheck: true},
  async (request) => {
    const auth = request.auth;
    if (auth === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }
    if (request.data?.expectedUid !== auth.uid) {
      throw new HttpsError("permission-denied", getBackendErrorMessage("ERROR_ACCOUNT_CHANGED"));
    }

    const firestore = getFirestore();
    const existingJob = await firestore.collection(ACCOUNT_DELETION_JOBS).doc(auth.uid).get();
    if (existingJob.exists) {
      return {accepted: true};
    }
    if (!hasRecentAuthentication(auth.token.auth_time)) {
      throw new HttpsError("failed-precondition", getBackendErrorMessage("ERROR_ACCOUNT_DELETION_REAUTH_REQUIRED"));
    }

    // Check revocation before creating a job from a still-unexpired ID token
    try {
      await getAuth().verifyIdToken(auth.rawToken, true);
    } catch (error) {
      if (error instanceof Error && "code" in error &&
        (error.code === "auth/id-token-revoked" || error.code === "auth/id-token-expired" ||
          error.code === "auth/user-not-found" || error.code === "auth/user-disabled")) {
        throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_ACCOUNT_DELETION_REAUTH_REQUIRED"));
      }
      throw error;
    }

    await enqueueAccountDeletion(firestore, auth.uid);
    return {accepted: true};
  },
);

/** Completes a new or requeued deletion job without polling */
export const completeAccountDeletion = onDocumentWritten(
  {
    document: `${ACCOUNT_DELETION_JOBS}/{userId}`,
    region: "europe-west1",
    memory: "512MiB",
    timeoutSeconds: 540,
    retry: true,
  },
  async (event) => {
    const after = event.data?.after;
    const requestedAt = after?.get("requestedAt");
    // Ignore completion and TTL expiry writes
    if (after === undefined || !(requestedAt instanceof Timestamp) ||
      requestedAt.isEqual(event.data?.before.get("requestedAt"))) {
      return;
    }

    const bucket = getStorage().bucket(APP_STORAGE_BUCKET);
    await processAccountDeletion(after.ref, requestedAt, getAuth(), async (userId) => {
      await bucket.deleteFiles({
        prefix: `users/${userId}/`,
        versions: true,
        force: true,
      });
    });
  },
);

/** Updates the affected Firebase accounts after RevenueCat reports a billing change */
export const syncRevenueCatSubscription = onRequest(
  {region: "europe-west8", secrets: [revenueCatApiKey, revenueCatWebhookSecret]},
  async (request, response) => {
    if (request.method !== "POST") {
      response.set("Allow", "POST").sendStatus(405);
      return;
    }
    if (!isRevenueCatWebhookAuthenticated(request.get("Authorization"), revenueCatWebhookSecret.value())) {
      response.sendStatus(401);
      return;
    }

    const userIds = revenueCatWebhookUserIds(request.body?.event);
    const config = {apiKey: revenueCatApiKey.value(), projectId: revenueCatProjectId.value()};
    try {
      await Promise.all(userIds.map((userId) => syncSubscriptionAccess(getFirestore(), userId, config)));
      response.status(200).end();
    } catch (error) {
      logger.error("RevenueCat subscription sync failed", {error});
      response.sendStatus(503);
    }
  },
);

/** Checks production subscription access after the free weekly allowance is exhausted */
export async function verifyAIMealSubscriptionAccess(userId: string): Promise<"subscribed" | "free" | "unavailable"> {
  try {
    const hasAccess = await hasProductionSubscriptionAccess(getFirestore(), userId, {
      apiKey: revenueCatApiKey.value(),
      projectId: revenueCatProjectId.value(),
    });
    return hasAccess ? "subscribed" : "free";
  } catch (error) {
    logger.error("AI meal subscription check failed", {error});
    return "unavailable";
  }
}

/** Returns the configured weekly limit for the signed-in app */
export const getAIMealFreeWeeklyLimit = onCall(
  {region: "europe-west8", enforceAppCheck: true},
  (request) => {
    if (request.auth === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }
    return getAIMealWeeklyLimit();
  },
);

/** Returns the weekly allowance settings for the signed-in app */
export const getAIMealFreeWeeklyConfig = onCall(
  {region: "europe-west8", enforceAppCheck: true},
  (request) => {
    if (request.auth === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }

    const weeklyLimitEnabled = isAIMealFreeWeeklyLimitEnabled();
    return {
      weeklyLimitEnabled,
      weeklyLimit: weeklyLimitEnabled ? getAIMealWeeklyLimit() : null,
    };
  },
);

/** Checks whether the signed-in user can open the AI meal form */
export const checkAIMealAccess = onCall(
  {region: "europe-west8", enforceAppCheck: true, secrets: [revenueCatApiKey]},
  async (request) => {
    const userId = request.auth?.uid;
    if (userId === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }

    if (await hasFreeAIMealAttempt(getFirestore(), userId)) {
      return true;
    }

    const subscriptionAccess = await verifyAIMealSubscriptionAccess(userId);
    if (subscriptionAccess === "unavailable") {
      throw new HttpsError("unavailable", getBackendErrorMessage("ERROR_SUBSCRIPTION_UNAVAILABLE"));
    }
    return subscriptionAccess === "subscribed";
  },
);

/** Generates an authenticated meal within the free allowance or with an active subscription */
export const generateAIMeal = onCall(
  {
    region: "europe-west8",
    enforceAppCheck: true,
    timeoutSeconds: 120,
    memory: "1GiB",
    secrets: [revenueCatApiKey],
  },
  async (request) => {
    const userId = request.auth?.uid;

    if (userId === undefined) {
      throw new HttpsError("unauthenticated", getBackendErrorMessage("ERROR_AUTHENTICATION_REQUIRED"));
    }

    return processCallableAIMeal(
      userId,
      request.data,
      () => verifyAIMealSubscriptionAccess(userId),
    );
  },
);

/** Keeps server-managed due timestamps aligned with client preferences */
export const syncNotificationSchedule = onDocumentWritten(
  {
    // Only the single preferences document under each user affects schedules
    document: "users/{userId}/notificationSettings/preferences",

    // Keep both functions together in the nearest configured European region
    region: "europe-west1",

    // Safe retries rely on schedule synchronization producing the same desired values
    retry: true,
  },
  async (event) => {
    const after = event.data?.after;

    // Deletions need no follow-up because their timestamps disappear with the document
    if (after === undefined || !after.exists) {
      return;
    }

    // Passing before and after data reveals activation and timezone changes
    await synchronizeNotificationSchedule(
      event.data?.before.data(),
      after.data() ?? {},
      after.ref,
      new Date(),
    );
  },
);

/** Finds and sends due notifications every ten minutes */
export const dispatchScheduledNotifications = onSchedule(
  {
    schedule: "every 10 minutes",

    timeZone: DEFAULT_TIMEZONE,
    region: "europe-west1",
    memory: "256MiB",

    // Leave enough time for multiple users and FCM batches in one invocation
    timeoutSeconds: 540,

    // Limit normal concurrency while transaction reservations still protect manual overlaps
    maxInstances: 1,

    // Transient scheduler failures may retry without duplicating reserved occurrences
    retryCount: 3,
    minBackoffSeconds: 30,
  },
  async () => {
    // Capture one clock value so every due comparison in this run is consistent
    await dispatchDueNotifications(
      getFirestore(),
      getMessaging(),
      new Date(),
    );
  },
);
