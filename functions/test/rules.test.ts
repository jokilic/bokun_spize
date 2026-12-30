import {randomUUID} from "node:crypto";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore, Timestamp} from "firebase-admin/firestore";
import {afterAll, describe, expect, it} from "vitest";

const host = process.env.FIRESTORE_EMULATOR_HOST;
const storageHost = process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT;
const uid = randomUUID();
const other = randomUUID();
const profile = `users/${uid}`;
const documents = `http://${host}/v1/projects/${project}/databases/(default)/documents`;

/** Emulate a signed-in client so the emulator evaluates rules on each REST call */
function headers(user: string) {
  const claims = {sub: user, user_id: user, aud: project, iat: 1, exp: 4102444800, firebase: {sign_in_provider: "password"}};
  const token = Buffer.from(JSON.stringify(claims)).toString("base64url");
  return {Authorization: `Bearer eyJhbGciOiJub25lIn0.${token}.`};
}

/** Run a client read, delete or field update against the configured rules */
async function request(path: string, method = "GET", fields: Record<string, unknown> = {}, user = uid) {
  const mask = new URLSearchParams(Object.keys(fields).map((field) => ["updateMask.fieldPaths", field]));
  const response = await fetch(`${documents}/${path}?${mask}`, {
    method,
    headers: {...headers(user), "Content-Type": "application/json"},
    body: method === "PATCH" ? JSON.stringify({fields}) : undefined,
  });
  return response.status;
}

describe.skipIf(!host || !project)("Firebase client permissions", () => {
  const app = initializeApp({projectId: project}, "rules-tests");
  const db = getFirestore(app);

  /** Release the trusted fixture client */
  afterAll(async () => {
    await deleteApp(app);
  });

  /** Cover both privilege creation and removal through document replacement */
  it("protects the profile while allowing normal registration and edits", async () => {
    const name = {stringValue: "User"};
    expect(await request(profile, "PATCH", {name, isAdmin: {booleanValue: true}})).toBe(403);
    expect(await request(profile, "PATCH", {name})).toBe(200);
    expect(await request(profile, "GET", {}, other)).toBe(403);
    await db.doc(profile).update({registeredAt: Timestamp.now(), isAdmin: false});
    expect(await request(profile, "PATCH", {name: {stringValue: "Updated"}})).toBe(200);
    for (const field of ["isAdmin", "isSubscriptionTester", "subscriptionAccess"]) {
      expect(await request(profile, "PATCH", {[field]: {booleanValue: true}})).toBe(403);
    }
    expect(await request(profile, "PATCH", {registeredAt: {timestampValue: "2020-01-01T00:00:00Z"}})).toBe(403);
    expect(await request(profile, "DELETE")).toBe(403);
  }, 15000);

  /** Clients can observe the published limit but cannot change server policy */
  it("restricts access to AI settings", async () => {
    const path = "appConfig/aiMealAllowance";
    await db.doc(path).set({ai_meal_free_weekly_limit: 7});
    await db.doc("serverConfig/ai").set({ai_meal_minute_limit: 2});
    expect(await request(path)).toBe(200);
    expect((await fetch(`${documents}/${path}`)).status).toBe(403);
    expect(await request(path, "PATCH", {ai_meal_free_weekly_limit: {integerValue: "999"}})).toBe(403);
    expect(await request(path, "DELETE")).toBe(403);
    expect(await request("serverConfig/ai")).toBe(403);
    expect(await request("serverConfig/ai", "PATCH", {ai_meal_minute_limit: {integerValue: "100"}})).toBe(403);
  });

  /** Verify owner-readable quota and server-only delivery state */
  it("protects quotas, dispatches and scheduling fields", async () => {
    const quota = `${profile}/weeklyAIMealTriggers/successful`;
    const dispatch = `${profile}/notificationDispatches/test`;
    const settings = `${profile}/notificationSettings/preferences`;
    await db.doc(quota).set({done: []});
    await db.doc(dispatch).set({status: "reserved"});
    await db.doc(settings).set({timezone: "UTC", locale: "en", weighReminderEnabled: false,
      dailySummaryEnabled: true, announcementsEnabled: true});
    expect(await request(quota)).toBe(200);
    expect(await request(quota, "DELETE")).toBe(403);
    expect(await request(dispatch, "DELETE")).toBe(403);
    expect(await request(settings, "PATCH", {locale: {stringValue: "hr"}})).toBe(200);
    expect(await request(settings, "PATCH", {nextDailySummaryAt: {timestampValue: "2026-01-01T00:00:00Z"}})).toBe(403);
  });

  /** Allow legitimate submissions while keeping inbox ordering and access protected */
  it("checks contact ownership, message content and creation time", async () => {
    const id = randomUUID();
    const path = `contactMessages/${id}`;
    const fields = {
      id: {stringValue: id}, message: {stringValue: "First line\nSecond line"},
      userUid: {stringValue: uid}, userEmail: {stringValue: "--"},
      appVersion: {stringValue: "1"}, platform: {stringValue: "Android"},
      createdAt: {timestampValue: "2025-01-01T00:00:00Z"},
    };
    expect(await request(path, "PATCH", {...fields, message: {stringValue: "  "}})).toBe(403);
    expect(await request(path, "PATCH", {...fields, createdAt: {timestampValue: "2099-01-01T00:00:00Z"}})).toBe(403);
    expect(await request(path, "PATCH", fields, other)).toBe(403);
    expect(await request(path, "PATCH", fields)).toBe(200);
    expect(await request(path)).toBe(403);
    await db.doc(`users/${other}`).set({isAdmin: true});
    expect(await request(path, "GET", {}, other)).toBe(200);
  });

  /** Validate a manual meal against the same constraints as summary inputs */
  it("accepts valid nutrition and rejects negative or infinite values", async () => {
    const id = randomUUID();
    const path = `${profile}/meals/${id}`;
    await db.doc(path).set({id, name: "Rice", emoji: null, color: null, createdAt: Timestamp.now(),
      mealDateTime: Timestamp.now(), nutrition: null, foods: null, originalText: null, isLoading: false,
      errors: null, imageStoragePath: null, metadata: {methodOfCreation: "manual"}});
    for (const calories of [120, -1, "Infinity"]) {
      const zero = {integerValue: "0"};
      const nutrition = {mapValue: {fields: {calories: {doubleValue: calories}, protein: zero, carbs: zero, fat: zero}}};
      expect(await request(path, "PATCH", {nutrition})).toBe(calories === 120 ? 200 : 403);
    }
    expect(await request(path, "PATCH", {imageStoragePath: {stringValue: `users/${other}/meal-images/${id}.jpg`}})).toBe(403);
  });

  /** Exercise Storage ownership, MIME matching, immutability and the Firestore deletion barrier */
  it.skipIf(!storageHost)("protects meal images during account deletion", async () => {
    const path = encodeURIComponent(`users/${other}/meal-images/${randomUUID()}.jpg`);
    const url = `http://${storageHost}/v0/b/bokun-spize-eu/o`;
    /** Submit a small object as a Firebase Storage client */
    async function upload(user: string, type: string) {
      return fetch(`${url}?uploadType=media&name=${path}`, {
        method: "POST", headers: {...headers(user), "Content-Type": type}, body: "test",
      });
    }
    expect((await upload(uid, "image/jpeg")).status).toBe(403);
    expect((await upload(other, "image/png")).status).toBe(403);
    expect((await upload(other, "image/jpeg")).status).toBe(200);
    expect((await upload(other, "image/jpeg")).status).toBe(403);
    await db.doc(`accountDeletionJobs/${other}`).set({requestedAt: Timestamp.now()});
    expect(await request(`users/${other}`, "GET", {}, other)).toBe(403);
    expect((await fetch(`${url}/${path}`, {headers: headers(other)})).status).toBe(403);
  }, 15000);
});
