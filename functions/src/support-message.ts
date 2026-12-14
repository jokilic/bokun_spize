import { createHash } from "node:crypto";
import { DocumentReference, FieldValue, Timestamp } from "firebase-admin/firestore";
import { Messaging } from "firebase-admin/messaging";
import * as logger from "firebase-functions/logger";

import { ACCOUNT_DELETION_JOBS } from "./account-deletion";
import {
  chunkDevices,
  deduplicateDevices,
  DeviceRegistration,
  getActiveNotificationDevices,
  groupDevicesByLocale,
} from "./dispatcher";
import { getSupportedLocale } from "./notification-config";
import { deleteUnregisteredSupportDevice } from "./support-reply";

const supportMessagesChannel = "support_messages";
const supportMessageCopy = {
  en: {
    title: "New support message",
    body: "Open the app to view it",
  },
  hr: {
    title: "Nova poruka podršci",
    body: "Otvori aplikaciju za pregled",
  },
};

/** Loads current devices for admins who can still access the support inbox */
export async function getActiveAdminDevices(contact: DocumentReference, now: Date): Promise<DeviceRegistration[]> {
  const firestore = contact.firestore;
  const admins = await firestore.collection("users").where("isAdmin", "==", true).get();
  const deletionJobs = firestore.collection(ACCOUNT_DELETION_JOBS);
  const deviceGroups = await Promise.all(admins.docs.map(async (admin) => {
    const [deletion, preferences] = await firestore.getAll(
      deletionJobs.doc(admin.id),
      admin.ref.collection("notificationSettings").doc("preferences"),
    );
    if (deletion?.exists !== false) {
      return [];
    }

    return getActiveNotificationDevices(admin.ref, now, getSupportedLocale(preferences?.get("locale")));
  }));
  return deduplicateDevices(deviceGroups.flat());
}

/** Keeps raw installation IDs out of the admin-readable contact document */
export function supportMessageDispatchHash(value: string): string {
  return createHash("sha256").update(value).digest("base64url");
}

/** Sends the alert and records completed destinations so retries can resume */
export async function notifyAdminsOfSupportMessage(contact: DocumentReference, messaging: Messaging): Promise<void> {
  const completedDestinations = await contact.firestore.runTransaction(async (transaction) => {
    const snapshot = await transaction.get(contact);
    if (!snapshot.exists || snapshot.get("adminPushCompletedAt") !== undefined) {
      return null;
    }

    const lease = snapshot.get("adminPushLeaseUntil");
    if (lease instanceof Timestamp && lease.toMillis() > Date.now()) {
      throw new Error("Support message dispatch is already running");
    }

    // Let another invocation take over if this one exceeds its 120-second timeout
    transaction.update(contact, { adminPushLeaseUntil: Timestamp.fromMillis(Date.now() + 180_000) });
    return new Set<string>(snapshot.get("adminPushCompletedDestinations"));
  });
  if (completedDestinations === null) {
    return;
  }

  try {
    const sentAt = new Date();
    const devices = await getActiveAdminDevices(contact, sentAt);
    const pending = devices.filter((device) => !completedDestinations.has(supportMessageDispatchHash(device.fid)));
    const notificationId = `support-message-${supportMessageDispatchHash(contact.id)}`;
    let retryRequired = false;

    for (const [locale, group] of groupDevicesByLocale(pending)) {
      for (const chunk of chunkDevices(group)) {
        const response = await messaging.sendEachForMulticast({
          fids: chunk.map((device) => device.fid),
          notification: supportMessageCopy[locale],
          data: {
            type: "supportMessage",
            route: "account",
            sentAt: sentAt.toISOString(),
          },
          android: {
            priority: "high",
            notification: { channelId: supportMessagesChannel, tag: notificationId },
          },
          apns: {
            headers: { "apns-push-type": "alert", "apns-priority": "10", "apns-collapse-id": notificationId },
            payload: { aps: { threadId: supportMessagesChannel, sound: "default" } },
          },
        }).catch(() => undefined);
        if (response === undefined) {
          retryRequired = true;
          continue;
        }

        const completed: string[] = [];
        const unregistered: DeviceRegistration[] = [];
        for (const [index, device] of chunk.entries()) {
          const result = response.responses[index];
          const isUnregistered = result?.error?.code === "messaging/installation-id-not-registered";
          if (result?.success || isUnregistered) {
            completed.push(supportMessageDispatchHash(device.fid));
          } else {
            retryRequired = true;
          }
          if (isUnregistered) {
            unregistered.push(device);
          }
        }

        if (completed.length > 0) {
          await contact.update({ adminPushCompletedDestinations: FieldValue.arrayUnion(...completed) });
        }
        await Promise.allSettled(unregistered.map(deleteUnregisteredSupportDevice));
      }
    }

    if (retryRequired) {
      logger.warn("Some support message notifications require a retry", { messageId: contact.id });
      throw new Error("Support message notification delivery incomplete");
    }

    await contact.update({
      adminPushCompletedAt: FieldValue.serverTimestamp(),
      adminPushCompletedDestinations: FieldValue.delete(),
      adminPushLeaseUntil: FieldValue.delete(),
    });
  } catch (error) {
    // Release the lease after a failure so the next attempt can resume immediately
    await contact.update({ adminPushLeaseUntil: FieldValue.delete() });
    throw error;
  }
}
