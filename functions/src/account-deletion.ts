/** Queues and completes account deletion independently of the requesting device */

import type {Auth} from "firebase-admin/auth";
import {type DocumentReference, type Firestore, Timestamp} from "firebase-admin/firestore";

export const ACCOUNT_DELETION_JOBS = "accountDeletionJobs";
export const RECENT_AUTH_SECONDS = 5 * 60;
export const DELETION_WRITE_BARRIER_MS = 60 * 60 * 1000;

/** Validates the actual sign-in time rather than the token refresh time */
export function hasRecentAuthentication(authTime: number, now = Date.now()): boolean {
  const age = Math.floor(now / 1000) - authTime;
  return age >= 0 && age <= RECENT_AUTH_SECONDS;
}

/** Creates the write barrier and records the deletion request in one transaction */
export async function enqueueAccountDeletion(
  firestore: Firestore,
  userId: string,
): Promise<void> {
  const reference = firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId);
  await firestore.runTransaction(async (transaction) => {
    const job = await transaction.get(reference);
    if (!job.exists) {
      transaction.create(reference, {requestedAt: Timestamp.now()});
    }
  });
}

/** Deletes Auth and treats an already-deleted user as a successful retry */
export async function deleteAuthAccount(auth: Auth, userId: string): Promise<void> {
  try {
    await auth.deleteUser(userId);
  } catch (error) {
    if (!(error instanceof Error && "code" in error && error.code === "auth/user-not-found")) {
      throw error;
    }
  }
}

/** Recursively removes the user subtree and support messages associated with the UID */
export async function deleteAccountDocuments(firestore: Firestore, userId: string): Promise<void> {
  await firestore.recursiveDelete(firestore.collection("users").doc(userId));

  const query = firestore.collection("contactMessages").where("userUid", "==", userId).limit(400);
  for (;;) {
    const messages = await query.get();
    if (messages.empty) {
      return;
    }

    const batch = firestore.batch();
    for (const message of messages.docs) {
      batch.delete(message.ref);
    }
    await batch.commit();
  }
}

/** Deletes the account and its data in one retryable run */
export async function processAccountDeletion(
  reference: DocumentReference,
  requestedAt: Timestamp,
  auth: Auth,
  deleteStorageObjects: (userId: string) => Promise<void>,
): Promise<void> {
  const job = await reference.get();
  if (!requestedAt.isEqual(job.get("requestedAt")) || job.get("expiresAt") !== undefined) {
    return;
  }

  await deleteAuthAccount(auth, reference.id);
  await deleteAccountDocuments(reference.firestore, reference.id);
  await deleteStorageObjects(reference.id);

  // Keep the write barrier until any previously issued Firebase ID tokens expire
  await reference.firestore.runTransaction(async (transaction) => {
    const currentJob = await transaction.get(reference);
    if (job.updateTime !== undefined && currentJob.updateTime?.isEqual(job.updateTime)) {
      transaction.set(reference, {
        expiresAt: Timestamp.fromMillis(Date.now() + DELETION_WRITE_BARRIER_MS),
      });
    }
  });
}
