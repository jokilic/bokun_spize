/** Keeps a short-lived, server-owned copy of production subscription access */

import {createHash, timingSafeEqual} from "node:crypto";
import {type Firestore, Timestamp} from "firebase-admin/firestore";

import {ACCOUNT_DELETION_JOBS} from "./account-deletion";

export type RevenueCatConfig = {apiKey: string; projectId: string};
export type SubscriptionAccess = {active: boolean; checkedAt: Timestamp; cacheUntil: Timestamp};
export type RevenueCatPage<T> = {items: T[]; next_page: string | null};
export type RevenueCatEntitlement = {lookup_key: string};
export type RevenueCatSubscription = {
  environment: string;
  gives_access: boolean;
  current_period_ends_at: number | null;
  entitlements: RevenueCatPage<RevenueCatEntitlement>;
};

export const REVENUECAT_API_ORIGIN = "https://api.revenuecat.com";
export const SUBSCRIPTION_ACCESS_CACHE_MS = 60_000;
export const REVENUECAT_SUBSCRIPTION_LOOKUP_KEY = "plus";

/** Authenticates the webhook against the complete configured Authorization header */
export function isRevenueCatWebhookAuthenticated(header: string | undefined, secret: string): boolean {
  if (!header || !secret) {
    return false;
  }
  const received = createHash("sha256").update(header).digest();
  const expected = createHash("sha256").update(`Bearer ${secret}`).digest();
  return timingSafeEqual(received, expected);
}

/** Finds all affected Firebase UIDs, including both sides of a purchase transfer */
export function revenueCatWebhookUserIds(event: unknown): string[] {
  if (typeof event !== "object" || event === null || !("type" in event) || typeof event.type !== "string") {
    return [];
  }

  const fields = event as Record<string, unknown>;
  if (event.type === "TEST" || (fields.environment === "SANDBOX" && event.type !== "TRANSFER")) {
    return [];
  }

  const ids = [fields.app_user_id, fields.original_app_user_id];
  for (const group of [fields.aliases, fields.transferred_from, fields.transferred_to]) {
    if (Array.isArray(group)) {
      ids.push(...group);
    }
  }

  // Only Firebase-generated UIDs belong in this application's user collection
  return [...new Set(ids.filter((id): id is string => typeof id === "string" && /^[A-Za-z0-9_-]{1,128}$/.test(id)))];
}

/** Reads a RevenueCat page and keeps authenticated requests on the RevenueCat API origin */
export async function fetchRevenueCatPage<T>(
  path: string,
  apiKey: string,
  signal: AbortSignal,
): Promise<RevenueCatPage<T> | null> {
  const url = new URL(path, REVENUECAT_API_ORIGIN);
  if (url.origin !== REVENUECAT_API_ORIGIN || !url.pathname.startsWith("/v2/")) {
    throw new Error("Invalid RevenueCat page URL");
  }

  const response = await fetch(url, {
    headers: {Authorization: `Bearer ${apiKey}`},
    redirect: "error",
    signal,
  });
  if (response.status === 404) {
    return null;
  }
  if (!response.ok) {
    throw new Error(`RevenueCat lookup failed with status ${response.status}`);
  }
  const page = await response.json() as RevenueCatPage<T>;
  if (!Array.isArray(page?.items) || (page.next_page !== null && typeof page.next_page !== "string")) {
    throw new Error("Invalid RevenueCat response");
  }
  return page;
}

/** Finds the subscription entitlement on a production subscription reporting active access */
export async function lookupProductionSubscriptionAccess(userId: string, config: RevenueCatConfig): Promise<SubscriptionAccess> {
  return lookupSubscriptionAccess(userId, config, "production");
}

/** Verify Plus in the requested RevenueCat environment, including paginated responses */
export async function lookupSubscriptionAccess(
  userId: string,
  config: RevenueCatConfig,
  environment: "production" | "sandbox",
): Promise<SubscriptionAccess> {
  if (!config.apiKey || !config.projectId) {
    throw new Error("RevenueCat server configuration is missing");
  }

  const checkedAt = Timestamp.now();
  const maxCacheUntil = checkedAt.toMillis() + SUBSCRIPTION_ACCESS_CACHE_MS;
  const signal = AbortSignal.timeout(5000);
  let pagePath: string | null = `/v2/projects/${encodeURIComponent(config.projectId)}/customers/${encodeURIComponent(userId)}/subscriptions?environment=${environment}&limit=100`;
  while (pagePath !== null) {
    const page: RevenueCatPage<RevenueCatSubscription> | null = await fetchRevenueCatPage(pagePath, config.apiKey, signal);
    for (const subscription of page?.items ?? []) {
      if (subscription.environment !== environment || !subscription.gives_access) {
        continue;
      }

      let entitlements: RevenueCatPage<RevenueCatEntitlement> | null = subscription.entitlements;
      while (entitlements !== null) {
        if (entitlements.items.some((entitlement) => entitlement.lookup_key === REVENUECAT_SUBSCRIPTION_LOOKUP_KEY)) {
          const cacheUntil = Math.min(maxCacheUntil, subscription.current_period_ends_at ?? maxCacheUntil);
          return {active: true, checkedAt, cacheUntil: Timestamp.fromMillis(cacheUntil)};
        }
        entitlements = entitlements.next_page ? await fetchRevenueCatPage(entitlements.next_page, config.apiKey, signal) : null;
      }
    }
    pagePath = page?.next_page ?? null;
  }

  return {active: false, checkedAt, cacheUntil: checkedAt};
}

/** Refreshes from RevenueCat and prevents older lookups or deleted accounts from overwriting state */
export async function syncSubscriptionAccess(
  firestore: Firestore,
  userId: string,
  config: RevenueCatConfig,
): Promise<boolean> {
  const user = firestore.collection("users").doc(userId);
  const deletion = firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId);
  const profile = await user.get();
  if (!profile.exists) {
    return false;
  }

  const access = await lookupProductionSubscriptionAccess(userId, config);
  return firestore.runTransaction(async (transaction) => {
    const [userSnapshot, deletionSnapshot] = await transaction.getAll(user, deletion);
    if (!userSnapshot?.exists || deletionSnapshot?.exists) {
      return false;
    }
    const existing = userSnapshot.get("subscriptionAccess") as SubscriptionAccess | undefined;
    const previousCheck = existing?.checkedAt;
    if (previousCheck instanceof Timestamp && previousCheck.toMillis() >= access.checkedAt.toMillis()) {
      const previousCacheUntil = existing?.cacheUntil;
      return existing?.active === true && (access.active ||
        (previousCacheUntil instanceof Timestamp && previousCacheUntil.toMillis() > Date.now()));
    }
    transaction.update(user, {subscriptionAccess: access});
    return access.active;
  });
}

/** Check production first and never persist sandbox access in the production cache */
export async function hasAIMealSubscriptionAccess(firestore: Firestore, userId: string, config: RevenueCatConfig): Promise<boolean> {
  const [user, deletion] = await firestore.getAll(
    firestore.collection("users").doc(userId),
    firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId),
  );
  if (!user?.exists || !deletion || deletion.exists) {
    return false;
  }
  const access = user?.get("subscriptionAccess") as SubscriptionAccess | undefined;
  const cacheUntil = access?.cacheUntil;
  if (access?.active === true && cacheUntil instanceof Timestamp && cacheUntil.toMillis() > Date.now()) {
    return true;
  }
  if (await syncSubscriptionAccess(firestore, userId, config)) {
    return true;
  }
  if (user.get("isSubscriptionTester") !== true) {
    return false;
  }

  const sandbox = await lookupSubscriptionAccess(userId, config, "sandbox");
  if (!sandbox.active) {
    return false;
  }

  // Permission or account state may have changed during the two RevenueCat requests
  const [currentUser, currentDeletion] = await firestore.getAll(user.ref, deletion.ref);
  return currentUser?.get("isSubscriptionTester") === true && !currentDeletion?.exists;
}
