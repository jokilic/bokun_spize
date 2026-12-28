import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import {afterEach, expect, it, vi} from "vitest";
import {
  hasAIMealSubscriptionAccess,
  isRevenueCatWebhookAuthenticated,
  lookupProductionSubscriptionAccess,
  revenueCatWebhookUserIds,
} from "../src/subscription-access";

const config = {apiKey: "test-api-key", projectId: "proj123"};

afterEach(() => vi.unstubAllGlobals());

/** Verifies that production access requires the Plus entitlement on an active production subscription */
it("accepts only Plus access on an active production subscription", async () => {
  const subscription = {
    environment: "sandbox",
    gives_access: true,
    current_period_ends_at: Date.now() + 20_000,
    entitlements: {items: [{lookup_key: "plus"}], next_page: null},
  };
  const fetch = vi.fn()
    .mockResolvedValueOnce(Response.json({items: [
      subscription,
      {...subscription, environment: "production", gives_access: false},
      {...subscription, environment: "production", entitlements: {items: [{lookup_key: "other"}], next_page: null}},
    ], next_page: null}))
    .mockResolvedValueOnce(Response.json({items: [
      {...subscription, environment: "production"},
    ], next_page: null}));
  vi.stubGlobal("fetch", fetch);

  await expect(lookupProductionSubscriptionAccess("firebaseUid", config)).resolves.toMatchObject({active: false});
  const access = await lookupProductionSubscriptionAccess("firebaseUid", config);
  expect(access.active).toBe(true);
  expect(access.cacheUntil.toMillis()).toBe(subscription.current_period_ends_at);
  expect(fetch.mock.calls[0]?.[0].searchParams.get("environment")).toBe("production");
});

/** Keeps a temporary API failure distinct from an inactive or missing customer */
it("treats a missing customer as free and propagates an API outage", async () => {
  vi.stubGlobal("fetch", vi.fn()
    .mockResolvedValueOnce(new Response(null, {status: 404}))
    .mockResolvedValueOnce(new Response(null, {status: 503})));

  await expect(lookupProductionSubscriptionAccess("firebaseUid", config)).resolves.toMatchObject({active: false});
  await expect(lookupProductionSubscriptionAccess("firebaseUid", config)).rejects.toThrow("503");
});

/** Counts both sides of a transfer while ignoring anonymous IDs and sandbox purchase events */
it("refreshes both identified accounts when a purchase moves", () => {
  expect(revenueCatWebhookUserIds({
    type: "TRANSFER",
    transferred_from: ["oldFirebaseUid", "$RCAnonymousID:abc"],
    transferred_to: ["newFirebaseUid", "newFirebaseUid"],
  })).toEqual(["oldFirebaseUid", "newFirebaseUid"]);
  expect(revenueCatWebhookUserIds({
    type: "INITIAL_PURCHASE", environment: "SANDBOX", app_user_id: "firebaseUid",
  })).toEqual([]);
});

/** Verifies the configured webhook Authorization header */
it("requires the exact bearer secret", () => {
  expect(isRevenueCatWebhookAuthenticated("Bearer correct", "correct")).toBe(true);
  expect(isRevenueCatWebhookAuthenticated("Bearer wrong", "correct")).toBe(false);
  expect(isRevenueCatWebhookAuthenticated(undefined, "correct")).toBe(false);
});

/** Only approved accounts can use sandbox Plus, and revocation takes effect without a cache delay */
it.skipIf(!process.env.FIRESTORE_EMULATOR_HOST)("keeps sandbox access separate from production", async () => {
  const app = initializeApp({projectId: "demo-subscriptions"}, "subscriptions");
  const db = getFirestore(app);
  const uid = "sandboxTester";
  const user = db.doc(`users/${uid}`);
  const fetch = vi.fn((url: URL) => {
    const sandbox = url.searchParams.get("environment") === "sandbox";
    return Promise.resolve(Response.json({
      items: sandbox ? [{
        environment: "sandbox",
        gives_access: true,
        current_period_ends_at: Date.now() + 60_000,
        entitlements: {items: [{lookup_key: "plus"}], next_page: null},
      }] : [],
      next_page: null,
    }));
  });
  vi.stubGlobal("fetch", fetch);

  try {
    await user.set({name: "Tester"});
    await expect(hasAIMealSubscriptionAccess(db, uid, config)).resolves.toBe(false);
    expect(fetch).toHaveBeenCalledTimes(1);

    await user.update({isSubscriptionTester: true});
    await expect(hasAIMealSubscriptionAccess(db, uid, config)).resolves.toBe(true);
    expect((await user.get()).get("subscriptionAccess.active")).toBe(false);

    await user.update({isSubscriptionTester: false});
    await expect(hasAIMealSubscriptionAccess(db, uid, config)).resolves.toBe(false);
  } finally {
    await user.delete();
    await deleteApp(app);
  }
});
