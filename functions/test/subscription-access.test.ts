import {afterEach, expect, it, vi} from "vitest";
import {
  isRevenueCatWebhookAuthenticated,
  lookupProductionSubscriptionAccess,
  revenueCatWebhookUserIds,
} from "../src/subscription-access";

const config = {apiKey: "test-api-key", projectId: "proj123"};

afterEach(() => vi.unstubAllGlobals());

/** Verifies that test purchases cannot populate the production access cache */
it("accepts paid access only on a production subscription that gives access", async () => {
  const subscription = {
    environment: "sandbox",
    gives_access: true,
    current_period_ends_at: Date.now() + 20_000,
    entitlements: {items: [{lookup_key: "premium"}], next_page: null},
  };
  const fetch = vi.fn()
    .mockResolvedValueOnce(Response.json({items: [
      subscription,
      {...subscription, environment: "production", gives_access: false},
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
