import { Firestore, Timestamp } from "firebase-admin/firestore";
import { Messaging } from "firebase-admin/messaging";
import * as logger from "firebase-functions/logger";
import { HttpsError } from "firebase-functions/v2/https";

import { ACCOUNT_DELETION_JOBS } from "./account-deletion";
import { SupportedLocale } from "./notification-config";

const announcementLocales = ["en", "hr"] as const;
const announcementIdPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
type BilingualAnnouncement = Record<SupportedLocale, { title: string; body: string }>;
type AnnouncementPushStatus = "sending" | "accepted" | "failed" | "unconfirmed";
type PushStatuses = Record<SupportedLocale, AnnouncementPushStatus>;

/** Validates both announcement translations */
export function parseAnnouncement(value: unknown): BilingualAnnouncement {
  if (typeof value !== "object" || value === null || !("en" in value) || !("hr" in value)) {
    throw new HttpsError("invalid-argument", "Both announcement translations are required");
  }

  return { en: parseAnnouncementTranslation(value.en), hr: parseAnnouncementTranslation(value.hr) };
}

/** Normalizes one translation before it is saved and sent */
export function parseAnnouncementTranslation(value: unknown): BilingualAnnouncement[SupportedLocale] {
  if (typeof value !== "object" || value === null || !("title" in value) || !("body" in value) ||
    typeof value.title !== "string" || typeof value.body !== "string") {
    throw new HttpsError("invalid-argument", "An announcement title and message are required");
  }

  const title = value.title.trim();
  const body = value.body.trim();
  if (!title || !body) {
    throw new HttpsError("invalid-argument", "An announcement title and message are required");
  }
  return { title, body };
}

/** Publishes a bilingual announcement once and reserves only new or explicitly rejected sends */
export async function publishBilingualAnnouncement(
  firestore: Firestore,
  messaging: Messaging,
  adminUid: string,
  data: { announcementId?: unknown; announcement?: unknown } | null | undefined,
): Promise<{ pushStatus: PushStatuses }> {
  const id = data?.announcementId;
  if (typeof id !== "string" || !announcementIdPattern.test(id)) {
    throw new HttpsError("invalid-argument", "A valid announcement ID is required");
  }
  const suppliedAnnouncement = data?.announcement === undefined ? undefined : parseAnnouncement(data.announcement);
  const reference = firestore.collection("announcements").doc(id);

  const reservation = await firestore.runTransaction(async (transaction) => {
    const [admin, deletion, existing] = await transaction.getAll(
      firestore.collection("users").doc(adminUid),
      firestore.collection(ACCOUNT_DELETION_JOBS).doc(adminUid),
      reference,
    );
    if (admin?.get("isAdmin") !== true || deletion?.exists !== false) {
      throw new HttpsError("permission-denied", "Only active admins can publish announcements");
    }

    if (!existing?.exists) {
      if (suppliedAnnouncement === undefined) {
        throw new HttpsError("not-found", "The announcement was not found");
      }
      const sentAt = Timestamp.now();
      const pushStatus: PushStatuses = { en: "sending", hr: "sending" };
      transaction.create(reference, {
        announcement: suppliedAnnouncement,
        sentAt,
        pushStatus,
      });
      return { announcement: suppliedAnnouncement, sentAt, pushStatus, locales: announcementLocales };
    }

    const announcement = parseAnnouncement(existing.get("announcement"));
    if (suppliedAnnouncement !== undefined && announcementLocales.some((locale) =>
      announcement[locale].title !== suppliedAnnouncement[locale].title || announcement[locale].body !== suppliedAnnouncement[locale].body,
    )) {
      throw new HttpsError("already-exists", "This announcement has already been published with different text");
    }

    const sentAt = existing.get("sentAt") as Timestamp;
    const pushStatus = existing.get("pushStatus") as PushStatuses;
    const locales = announcementLocales.filter((locale) => pushStatus[locale] === "failed");
    for (const locale of locales) {
      transaction.update(reference, `pushStatus.${locale}`, "sending");
    }
    return { announcement, sentAt, pushStatus, locales };
  });

  // Publication has committed, so each push and status write can finish independently
  const pushStatus = { ...reservation.pushStatus };
  await Promise.all(reservation.locales.map(async (locale) => {
    const status = await sendAnnouncementPush(messaging, id, locale, reservation.announcement[locale], reservation.sentAt);
    try {
      await reference.update(`pushStatus.${locale}`, status);
      pushStatus[locale] = status;
    } catch (error) {
      // The write may have committed despite the error, so never resend here
      pushStatus[locale] = "unconfirmed";
      logger.error("Saving announcement push status failed", { announcementId: id, locale, status, error });
    }
  }));

  return { pushStatus };
}

/** Sends one locale and distinguishes known rejections from ambiguous send outcomes */
export async function sendAnnouncementPush(
  messaging: Messaging,
  id: string,
  locale: SupportedLocale,
  notification: BilingualAnnouncement[SupportedLocale],
  sentAt: Timestamp,
): Promise<AnnouncementPushStatus> {
  try {
    await messaging.send({
      topic: `announcements_${locale}`,
      notification,
      data: {
        type: "announcement",
        route: "account",
        sentAt: sentAt.toDate().toISOString(),
      },
      android: { notification: { channelId: "announcements", tag: id } },
      apns: {
        headers: { "apns-push-type": "alert" },
        payload: { aps: { threadId: "announcements", sound: "default" } },
      },
    });
    return "accepted";
  } catch (error) {
    const code = error instanceof Error && "code" in error ? error.code : undefined;
    logger.warn("Announcement push failed", { announcementId: id, locale, code });
    switch (code) {
    case "messaging/invalid-argument":
    case "messaging/invalid-recipient":
    case "messaging/invalid-payload":
    case "messaging/invalid-options":
    case "messaging/payload-size-limit-exceeded":
    case "messaging/authentication-error":
    case "messaging/mismatched-credential":
    case "messaging/topics-message-rate-exceeded":
    case "messaging/message-rate-exceeded":
      return "failed";
    default:
      return "unconfirmed";
    }
  }
}
