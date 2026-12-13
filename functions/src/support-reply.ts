import { DocumentReference, Firestore, Timestamp } from "firebase-admin/firestore";
import { Messaging } from "firebase-admin/messaging";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";

import { ACCOUNT_DELETION_JOBS } from "./account-deletion";
import { getBackendErrorMessage } from "./error-messages";
import {
  chunkDevices,
  DeviceRegistration,
  getActiveNotificationDevices,
  groupDevicesByLocale,
} from "./dispatcher";
import { getSupportedLocale } from "./notification-config";

export type SupportReplyPushStatus = "pending" | "accepted" | "partial" | "noDevices" | "failed";

const supportReplyCopy = {
  en: {
    title: "Reply from support",
    body: "View in your notifications",
  },
  hr: {
    title: "Odgovor od podrške",
    body: "Pogledaj u svojim obavijestima",
  },
};

/** Saves the reply before contacting FCM and uses the contact document to enforce one reply */
export async function saveAndNotifySupportReply(
  firestore: Firestore,
  messaging: Messaging,
  adminUid: string,
  data: { messageId?: unknown; text?: unknown } | null | undefined,
): Promise<{ text: string; pushStatus: SupportReplyPushStatus }> {
  const messageId = data?.messageId;
  const rawText = data?.text;
  if (typeof messageId !== "string" || messageId.length === 0 ||
    Buffer.byteLength(messageId) > 1500 || messageId.includes("/") ||
    messageId === "." || messageId === ".." ||
    typeof rawText !== "string" || rawText.length > 5000 || rawText.trim().length === 0) {
    throw new HttpsError("invalid-argument", getBackendErrorMessage("ERROR_SUPPORT_INVALID_REPLY"));
  }

  const text = rawText.trim();
  const users = firestore.collection("users");
  const deletionJobs = firestore.collection(ACCOUNT_DELETION_JOBS);
  const contactReference = firestore.collection("contactMessages").doc(messageId);
  const reservation = await firestore.runTransaction(async (transaction) => {
    const [admin, adminDeletion] = await transaction.getAll(users.doc(adminUid), deletionJobs.doc(adminUid));
    if (admin?.get("isAdmin") !== true || adminDeletion?.exists !== false) {
      throw new HttpsError("permission-denied", getBackendErrorMessage("ERROR_SUPPORT_ADMIN_REQUIRED"));
    }

    const contact = await transaction.get(contactReference);
    if (!contact.exists) {
      throw new HttpsError("not-found", getBackendErrorMessage("ERROR_SUPPORT_MESSAGE_NOT_FOUND"));
    }

    const existing = contact.get("reply");
    if (existing !== undefined) {
      return { existing: { text: existing.text as string, pushStatus: existing.pushStatus as SupportReplyPushStatus } };
    }

    const userUid = contact.get("userUid");
    if (typeof userUid !== "string" || userUid.length === 0 || userUid === "--" ||
      userUid.includes("/") || (await transaction.get(deletionJobs.doc(userUid))).exists) {
      throw new HttpsError("failed-precondition", getBackendErrorMessage("ERROR_SUPPORT_SENDER_UNAVAILABLE"));
    }

    const originalMessage = contact.get("message");
    if (typeof originalMessage !== "string") {
      throw new HttpsError("failed-precondition", getBackendErrorMessage("ERROR_SUPPORT_ORIGINAL_MESSAGE_UNAVAILABLE"));
    }

    const user = users.doc(userUid);
    const sentAt = Timestamp.now();
    const reply = { text, sentAt };
    transaction.create(user.collection("notificationSupportReplies").doc(messageId), {
      ...reply,
      originalMessage,
    });
    transaction.update(contactReference, { reply: { ...reply, adminUid, pushStatus: "pending" } });
    return { user, sentAt };
  });

  if (reservation.existing !== undefined) {
    return reservation.existing;
  }

  const { user, sentAt } = reservation;
  const pushStatus = await notifySupportReply(messaging, user, messageId, sentAt.toDate());
  await firestore.runTransaction(async (transaction) => {
    const contact = await transaction.get(contactReference);
    // The admin may have deleted the contact message while FCM was processing the push
    const savedAt = contact.get("reply.sentAt");
    if (savedAt instanceof Timestamp && sentAt.isEqual(savedAt)) {
      transaction.update(contactReference, { "reply.pushStatus": pushStatus });
    }
  });

  return { text, pushStatus };
}

/** Sends localized alerts while keeping the reply text in the owner's Firestore history */
export async function notifySupportReply(
  messaging: Messaging,
  user: DocumentReference,
  messageId: string,
  sentAt: Date,
): Promise<SupportReplyPushStatus> {
  try {
    const preferences = await user.collection("notificationSettings").doc("preferences").get();
    const defaultLocale = getSupportedLocale(preferences.get("locale"));
    const devices = await getActiveNotificationDevices(user, sentAt, defaultLocale);
    if (devices.length === 0) {
      return "noDevices";
    }

    let accepted = 0;
    for (const [locale, group] of groupDevicesByLocale(devices)) {
      for (const chunk of chunkDevices(group)) {
        try {
          const response = await messaging.sendEachForMulticast({
            fids: chunk.map((device) => device.fid),
            notification: supportReplyCopy[locale],
            data: {
              type: "supportReply",
              route: "account",
              sentAt: sentAt.toISOString(),
            },
            android: {
              priority: "high",
              notification: { channelId: "support_replies", tag: messageId },
            },
            apns: {
              headers: { "apns-push-type": "alert", "apns-priority": "10" },
              payload: { aps: { threadId: "support_replies", sound: "default" } },
            },
          });
          accepted += response.successCount;

          await Promise.allSettled(response.responses.map(async (result, index) => {
            const device = chunk[index];
            if (device !== undefined && result.error?.code === "messaging/installation-id-not-registered") {
              await deleteUnregisteredSupportDevice(device);
            }
          }));
        } catch {
          logger.warn("Support reply multicast request failed", { messageId, deviceCount: chunk.length });
        }
      }
    }

    if (accepted === devices.length) {
      return "accepted";
    }
    return accepted > 0 ? "partial" : "failed";
  } catch {
    logger.warn("Preparing support reply notification delivery failed", { messageId });
    return "failed";
  }
}

/** Removes a rejected FID only if the device has not refreshed its registration */
export async function deleteUnregisteredSupportDevice(device: DeviceRegistration): Promise<void> {
  await device.reference.firestore.runTransaction(async (transaction) => {
    const current = await transaction.get(device.reference);
    if (current.get("fid") === device.fid) {
      transaction.delete(device.reference);
    }
  });
}
