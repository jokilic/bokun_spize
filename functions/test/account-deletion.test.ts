import {randomUUID} from "node:crypto";
import {deleteApp, initializeApp} from "firebase-admin/app";
import type {Auth} from "firebase-admin/auth";
import {getFirestore, Timestamp} from "firebase-admin/firestore";
import {afterAll, describe, expect, it, vi} from "vitest";
import {
  ACCOUNT_DELETION_JOBS,
  enqueueAccountDeletion,
  hasRecentAuthentication,
  processAccountDeletion,
} from "../src/account-deletion";
import {AI_MEAL_FAILED_DOCUMENT_ID, AI_MEAL_INVALID_DOCUMENT_ID, AI_MEAL_PENDING_DOCUMENT_ID, AI_MEAL_SUCCESSFUL_DOCUMENT_ID, WEEKLY_AI_MEAL_TRIGGERS_COLLECTION} from "../src/meal-ai";

/** Exercises the five-minute window against the original authentication time */
it("requires recent authentication", () => {
  const now = 1_000_000;
  expect(hasRecentAuthentication(700, now)).toBe(true);
  expect(hasRecentAuthentication(699, now)).toBe(false);
  expect(hasRecentAuthentication(1001, now)).toBe(false);
});

describe.skipIf(process.env.FIRESTORE_EMULATOR_HOST === undefined)("account deletion queue", () => {
  const app = initializeApp({projectId: "demo-account-deletion"}, "account-deletion-tests");
  const firestore = getFirestore(app);

  /** Releases the emulator client */
  afterAll(async () => {
    await firestore.terminate();
    await deleteApp(app);
  });

  /** Verifies one-pass cleanup and safe retries after a storage failure */
  it("retries an interrupted deletion and leaves unrelated data intact", async () => {
    const userId = randomUUID();
    const job = firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId);
    const user = firestore.collection("users").doc(userId);
    const triggers = user.collection(WEEKLY_AI_MEAL_TRIGGERS_COLLECTION);
    const nested = triggers.doc("missing-parent").collection("leases").doc("orphan");
    const successful = triggers.doc(AI_MEAL_SUCCESSFUL_DOCUMENT_ID);
    const invalid = triggers.doc(AI_MEAL_INVALID_DOCUMENT_ID);
    const failed = triggers.doc(AI_MEAL_FAILED_DOCUMENT_ID);
    const pending = triggers.doc(AI_MEAL_PENDING_DOCUMENT_ID);
    const contact = firestore.collection("contactMessages").doc(userId);
    const unrelated = firestore.collection("contactMessages").doc(randomUUID());
    await Promise.all([
      nested.set({leaseId: "test"}),
      successful.set({done: []}),
      failed.set({done: []}),
      invalid.set({done: [], cooldownUntil: null}),
      pending.set({reservations: []}),
      contact.set({userUid: userId}),
      unrelated.set({userUid: "another-user"}),
    ]);

    await Promise.all([
      enqueueAccountDeletion(firestore, userId),
      enqueueAccountDeletion(firestore, userId),
    ]);
    const requestedAt = (await job.get()).get("requestedAt") as Timestamp;
    const deleteUser = vi.fn()
      .mockResolvedValueOnce(undefined)
      .mockRejectedValue(Object.assign(new Error("Already deleted"), {
        code: "auth/user-not-found",
      }));
    const auth = {deleteUser} as unknown as Auth;
    const deleteStorage = vi.fn<(userId: string) => Promise<void>>()
      .mockRejectedValueOnce(new Error("Storage unavailable"))
      .mockResolvedValue(undefined);

    await expect(processAccountDeletion(job, requestedAt, auth, deleteStorage)).rejects.toThrow("Storage unavailable");
    expect(deleteUser).toHaveBeenCalledExactlyOnceWith(userId);
    expect((await job.get()).get("expiresAt")).toBeUndefined();
    expect((await nested.get()).exists).toBe(false);
    expect((await successful.get()).exists).toBe(false);
    expect((await invalid.get()).exists).toBe(false);
    expect((await failed.get()).exists).toBe(false);
    expect((await pending.get()).exists).toBe(false);
    expect((await contact.get()).exists).toBe(false);
    expect((await unrelated.get()).exists).toBe(true);

    await enqueueAccountDeletion(firestore, userId);
    expect((await job.get()).get("requestedAt")).toEqual(requestedAt);
    await processAccountDeletion(job, requestedAt, auth, deleteStorage);
    await processAccountDeletion(job, requestedAt, auth, deleteStorage);
    const completed = (await job.get()).data();
    expect(completed).toEqual({expiresAt: expect.any(Timestamp)});
    expect(deleteStorage.mock.calls).toEqual([[userId], [userId]]);
    expect(deleteUser).toHaveBeenCalledTimes(2);
    await unrelated.delete();
  }, 30_000);
});
