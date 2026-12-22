import { randomUUID } from "node:crypto";
import { deleteApp, initializeApp } from "firebase-admin/app";
import { Firestore, getFirestore } from "firebase-admin/firestore";
import type { Messaging } from "firebase-admin/messaging";
import { afterAll, describe, expect, it, vi } from "vitest";

import { parseAnnouncement, publishBilingualAnnouncement } from "../src/announcements";

const announcement = {
  en: { title: "Title".repeat(30), body: "Message".repeat(500) },
  hr: { title: "Naslov", body: "Poruka" },
};

/** Replaces FCM so tests can never broadcast to real subscribers */
function mockMessaging() {
  const send = vi.fn().mockResolvedValue("accepted");
  return { send, messaging: { send } as unknown as Messaging };
}

describe("announcement publication", () => {
  it("preserves long translations and trims surrounding whitespace", () => {
    expect(parseAnnouncement({
      ...announcement,
      hr: { title: " Naslov ", body: " Poruka " },
    })).toEqual(announcement);
  });

  it("requires nonblank titles and messages in both languages", () => {
    expect(() => parseAnnouncement({ en: announcement.en })).toThrow();
    expect(() => parseAnnouncement({ ...announcement, hr: { title: " ", body: "Poruka" } })).toThrow();
    expect(() => parseAnnouncement({ ...announcement, en: { title: "Title", body: " " } })).toThrow();
    expect(() => parseAnnouncement({ ...announcement, en: { title: 1, body: "Message" } })).toThrow();
  });

  it("rejects malformed IDs before accessing Firestore", async () => {
    const { messaging } = mockMessaging();
    await expect(publishBilingualAnnouncement({} as Firestore, messaging, "admin", {
      announcementId: "invalid/id", announcement,
    })).rejects.toMatchObject({ code: "invalid-argument" });
  });

  it("reports a saved announcement even if one push status write fails", async () => {
    const { messaging, send } = mockMessaging();
    const update = vi.fn().mockRejectedValueOnce(new Error("Write timeout")).mockResolvedValue(undefined);
    const create = vi.fn();
    const transaction = {
      getAll: async () => [{ get: () => true }, { exists: false }, { exists: false }],
      create,
    };
    const db = {
      collection: () => ({ doc: () => ({ update }) }),
      runTransaction: (run: (tx: typeof transaction) => unknown) => run(transaction),
    } as unknown as Firestore;
    const result = await publishBilingualAnnouncement(db, messaging, "admin", {
      announcementId: randomUUID(), announcement,
    });
    expect(create).toHaveBeenCalledOnce();
    expect(send).toHaveBeenCalledTimes(2);
    expect(update).toHaveBeenCalledTimes(2);
    expect(result.pushStatus).toEqual({ en: "unconfirmed", hr: "accepted" });
  });
});

const app = process.env.FIRESTORE_EMULATOR_HOST ?
  initializeApp({ projectId: "demo-news-" + randomUUID().slice(0, 8) }, "announcements") : null;

describe.skipIf(!app)("announcement transactions in Firestore", () => {
  afterAll(async () => {
    if (app) await deleteApp(app);
  });

  it("blocks non-admins and admins pending deletion before writing or sending", async () => {
    const db = getFirestore(app!);
    const { messaging, send } = mockMessaging();
    const announcementId = randomUUID();
    await db.doc("users/member").set({ isAdmin: false });
    await db.doc("users/deleting").set({ isAdmin: true });
    await db.doc("accountDeletionJobs/deleting").set({ pending: true });
    for (const uid of ["unknown", "member", "deleting"]) {
      await expect(publishBilingualAnnouncement(db, messaging, uid, { announcementId, announcement }))
        .rejects.toMatchObject({ code: "permission-denied" });
    }
    expect((await db.doc(`announcements/${announcementId}`).get()).exists).toBe(false);
    expect(send).not.toHaveBeenCalled();
  });

  it("saves the full announcement and retries only a rejected topic", async () => {
    const db = getFirestore(app!);
    await db.doc("users/admin").set({ isAdmin: true });
    const { messaging, send } = mockMessaging();
    send.mockRejectedValueOnce(
      Object.assign(new Error("Oversized"), { code: "messaging/payload-size-limit-exceeded" }),
    );
    const announcementId = randomUUID();
    const request = { announcementId, announcement };
    const result = await publishBilingualAnnouncement(db, messaging, "admin", request);
    expect(result.pushStatus).toEqual({ en: "failed", hr: "accepted" });
    const ref = db.doc(`announcements/${announcementId}`);
    const saved = await ref.get();
    expect(saved.data()).toMatchObject({ announcement, pushStatus: result.pushStatus });
    for (const locale of ["en", "hr"] as const) {
      expect(send).toHaveBeenCalledWith(expect.objectContaining({
        topic: `announcements_${locale}`, notification: announcement[locale],
        data: { type: "announcement", route: "account", sentAt: saved.get("sentAt").toDate().toISOString() },
      }));
    }
    const retry = await publishBilingualAnnouncement(db, messaging, "admin", { announcementId });
    expect(retry.pushStatus).toEqual({ en: "accepted", hr: "accepted" });
    expect(send).toHaveBeenLastCalledWith(expect.objectContaining({ topic: "announcements_en" }));
    expect((await ref.get()).data()).toMatchObject({ sentAt: saved.get("sentAt"), pushStatus: retry.pushStatus });
    await publishBilingualAnnouncement(db, messaging, "admin", request);
    await expect(publishBilingualAnnouncement(db, messaging, "admin", {
      announcementId, announcement: { ...announcement, en: announcement.hr },
    })).rejects.toMatchObject({ code: "already-exists" });
    expect(send).toHaveBeenCalledTimes(3);
  });

  it("prevents duplicate broadcasts during concurrent submissions and after ambiguous sends", async () => {
    const db = getFirestore(app!);
    await db.doc("users/admin").set({ isAdmin: true });
    const { messaging, send } = mockMessaging();
    send.mockRejectedValue(new Error("Timeout"));
    const request = { announcementId: randomUUID(), announcement };
    await Promise.all([
      publishBilingualAnnouncement(db, messaging, "admin", request),
      publishBilingualAnnouncement(db, messaging, "admin", request),
    ]);
    const result = await publishBilingualAnnouncement(db, messaging, "admin", request);
    expect(result.pushStatus).toEqual({ en: "unconfirmed", hr: "unconfirmed" });
    expect(send).toHaveBeenCalledTimes(2);
  }, 15000);
});
