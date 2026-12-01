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
export const REVENUECAT_SUBSCRIPTION_LOOKUP_KEY = "premium";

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
  if (!config.apiKey || !config.projectId) {
    throw new Error("RevenueCat server configuration is missing");
  }

  const checkedAt = Timestamp.now();
  const maxCacheUntil = checkedAt.toMillis() + SUBSCRIPTION_ACCESS_CACHE_MS;
  const signal = AbortSignal.timeout(5000);
  let pagePath: string | null = `/v2/projects/${encodeURIComponent(config.projectId)}/customers/${encodeURIComponent(userId)}/subscriptions?environment=production&limit=100`;
  while (pagePath !== null) {
    const page: RevenueCatPage<RevenueCatSubscription> | null = await fetchRevenueCatPage(pagePath, config.apiKey, signal);
    for (const subscription of page?.items ?? []) {
      if (subscription.environment !== "production" || !subscription.gives_access) {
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

/** Locates the server-owned entitlement record in the account's deletion subtree */
export function subscriptionAccessDocument(firestore: Firestore, userId: string) {
  // Keep the existing document path shared with Firestore rules
  return firestore.collection("users").doc(userId).collection("subscriptionAccess").doc("premium");
}

/** Refreshes from RevenueCat and prevents older lookups or deleted accounts from overwriting state */
export async function syncSubscriptionAccess(
  firestore: Firestore,
  userId: string,
  config: RevenueCatConfig,
): Promise<boolean> {
  const reference = subscriptionAccessDocument(firestore, userId);
  const user = firestore.collection("users").doc(userId);
  const deletion = firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId);
  const profile = await user.get();
  if (!profile.exists) {
    return false;
  }

  const access = await lookupProductionSubscriptionAccess(userId, config);
  return firestore.runTransaction(async (transaction) => {
    const [userSnapshot, deletionSnapshot, existing] = await transaction.getAll(user, deletion, reference);
    if (!userSnapshot?.exists || deletionSnapshot?.exists) {
      return false;
    }
    const previousCheck = existing?.get("checkedAt");
    if (previousCheck instanceof Timestamp && previousCheck.toMillis() >= access.checkedAt.toMillis()) {
      const previousCacheUntil = existing?.get("cacheUntil");
      return existing?.get("active") === true && (access.active ||
        (previousCacheUntil instanceof Timestamp && previousCacheUntil.toMillis() > Date.now()));
    }
    transaction.set(reference, access);
    return access.active;
  });
}

/** Reuses fresh positive access and verifies missing, expired, or inactive records with RevenueCat */
export async function hasProductionSubscriptionAccess(firestore: Firestore, userId: string, config: RevenueCatConfig): Promise<boolean> {
  const [record, deletion] = await firestore.getAll(
    subscriptionAccessDocument(firestore, userId),
    firestore.collection(ACCOUNT_DELETION_JOBS).doc(userId),
  );
  if (deletion?.exists) {
    return false;
  }
  const cacheUntil = record?.get("cacheUntil");
  if (record?.get("active") === true && cacheUntil instanceof Timestamp && cacheUntil.toMillis() > Date.now()) {
    return true;
  }
  return syncSubscriptionAccess(firestore, userId, config);
}
