import {ApiError, type GenerateContentResponse} from "@google/genai";
import {randomUUID} from "node:crypto";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {type DocumentReference, getFirestore, Timestamp, type Transaction} from "firebase-admin/firestore";
import {afterAll, describe, expect, it, vi} from "vitest";

import {AI_FULL_MODEL, AI_LITE_MODEL} from "../src/ai-config";
import {DEFAULT_AI_SETTINGS, parseAISettings} from "../src/ai-remote-config";
import {
  buildMealContentParts,
  claimPendingAIMeal,
  finalizePendingAIMeal,
  generateMeal,
  getAIMealGenerationClaimReference,
  getAIMealQuota,
  getInvalidAIMealState,
  hasFreeAIMealAttempt,
  invalidInputCooldownError,
  isPendingAIMeal,
  MEAL_TYPES,
  MealResponseError,
  NoFoodInImageError,
  NoFoodInTextError,
  parseAIMealCallableInput,
  parseGeneratedMeal,
} from "../src/meal-ai";

const nutrition = {
  calories: 420,
  protein: 30,
  carbs: 35,
  fat: 18,
};

describe("localized AI meals", () => {
  it.each([...MEAL_TYPES, null])("parses bilingual meal text with meal type %s", (mealType) => {
    const meal = parseGeneratedMeal(JSON.stringify({
      status: "meal",
      meal: {
        name: {
          en: "Chicken salad",
          hr: "Pileća salata",
        },
        emoji: "🥗",
        color: "#5F9E52",
        nutrition,
        mealSummary: {
          en: "The chicken provides protein. The vegetables add fiber.",
          hr: "Piletina je izvor proteina. Povrće obroku dodaje vlakna.",
          mealType,
        },
        foods: [{
          name: {
            en: "Chicken",
            hr: "Piletina",
          },
          emoji: "🥗",
          color: "#C98B62",
          quantity: 150,
          unit: {
            en: "g",
            hr: "g",
          },
          nutrition,
        }],
      },
    }), false);

    expect(meal.name.en).toBe("Chicken salad");
    expect(meal.name.hr).toBe("Pileća salata");
    expect(meal.mealSummary).toEqual({
      en: "The chicken provides protein. The vegetables add fiber.",
      hr: "Piletina je izvor proteina. Povrće obroku dodaje vlakna.",
      mealType,
    });
    expect(meal.foods[0].name.en).toBe("Chicken");
    expect(meal.foods[0].name.hr).toBe("Piletina");
    expect(meal.foods[0].nutrition).toEqual(nutrition);
  });

  it("passes callable WebP bytes to Gemini as inline data", () => {
    const imageBase64 = Buffer.from("RIFF0000WEBP").toString("base64");
    const input = parseAIMealCallableInput({
      mealId: "123e4567-e89b-12d3-a456-426614174000",
      languageCode: "en",
      imageBase64,
      imageContentType: "image/webp",
      imageBlurHash: "blur-hash",
    });

    expect(input.image?.base64).toBe(imageBase64);
    expect(buildMealContentParts({
      text: "Chicken salad",
      imageBase64: input.image?.base64 ?? null,
      imageContentType: input.image?.contentType ?? null,
    })).toEqual([
      {text: "Chicken salad"},
      {
        inlineData: {
          mimeType: "image/webp",
          data: imageBase64,
        },
      },
    ]);
  });

  /** Rejects a blank description without a photo before reserving quota */
  it("writes bilingual guidance when the meal has no input", async () => {
    const transaction = {
      get: vi.fn()
        .mockResolvedValueOnce({exists: false})
        .mockResolvedValueOnce({
          data: () => ({isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "  "}),
        })
        .mockResolvedValueOnce({exists: false, data: () => undefined}),
      set: vi.fn(),
      update: vi.fn(),
    };
    const user = {id: "user", collection: vi.fn()};
    const claims = {parent: user, doc: vi.fn()};
    claims.doc.mockReturnValue({parent: claims});
    user.collection.mockReturnValue(claims);
    const meal = {
      id: "meal",
      parent: {parent: user},
      firestore: {
        collection: () => ({doc: vi.fn()}),
        runTransaction: (run: (transaction: Transaction) => Promise<unknown>) =>
          run(transaction as unknown as Transaction),
      },
    } as unknown as DocumentReference;

    await expect(claimPendingAIMeal(meal, "empty-lease", false, "unchecked", DEFAULT_AI_SETTINGS))
      .resolves.toEqual({status: "invalid-input"});
    expect(transaction.get).toHaveBeenCalledTimes(3);
    expect(transaction.set).not.toHaveBeenCalled();
    expect(transaction.update).toHaveBeenCalledWith(meal, {
      isLoading: false,
      errors: [{code: "MISSING_INPUT"}],
      metadata: {methodOfCreation: "ai"},
    });
  });
});

describe.skipIf(process.env.FIRESTORE_EMULATOR_HOST === undefined)("AI meal outcome storage", () => {
  const app = initializeApp({projectId: "demo-ai-meal-outcomes"}, "ai-meal-outcome-tests");
  const firestore = getFirestore(app);

  /** Releases the Firestore emulator client */
  afterAll(async () => {
    await firestore.terminate();
    await deleteApp(app);
  });

  /** Verify subscription access at the daily boundary even with weekly slots left */
  it.each([
    {access: "free", expected: "rate-limited"},
    {access: "subscribed", expected: "claimed"},
    {access: "unavailable", expected: "subscription-unavailable"},
  ] as const)("checks the daily limit with $access access", async ({access, expected}) => {
    const user = firestore.collection("users").doc(randomUUID());
    const triggers = user.collection("weeklyAIMealTriggers");
    const meal = user.collection("meals").doc(randomUUID());
    const settings = parseAISettings({ai_meal_free_daily_limit: 2});
    await meal.set({isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "Rice"});
    await triggers.doc("failed").set({done: [Timestamp.now()]});
    await triggers.doc("pending").set({reservations: [{mealId: "other", claimedAt: Timestamp.now()}]});

    const initial = await claimPendingAIMeal(meal, "lease", false, "unchecked", settings);
    expect(initial.status).toBe("subscription-required");
    expect((await claimPendingAIMeal(meal, "lease", false, access, settings)).status).toBe(expected);
    const reservations = (await triggers.doc("pending").get()).data()?.reservations;
    expect(reservations).toHaveLength(access === "subscribed" ? 2 : 1);
  });

  /** Guard a replacement document against stale generation results */
  it("leaves a replacement meal untouched and blocks access during deletion", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const meal = user.collection("meals").doc(randomUUID());
    const pending = {isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "Rice"};
    await meal.set(pending);
    expect((await claimPendingAIMeal(meal, "old", false, "unchecked", DEFAULT_AI_SETTINGS)).status).toBe("claimed");
    await meal.delete();
    await meal.set(pending);
    expect(await finalizePendingAIMeal(meal, "old", {isLoading: false}, "successful")).toEqual({finalized: false, cooldownUntil: null});
    expect((await meal.get()).data()).toEqual(pending);
    await firestore.doc(`accountDeletionJobs/${user.id}`).set({requestedAt: Timestamp.now()});
    expect(await hasFreeAIMealAttempt(firestore, user.id, DEFAULT_AI_SETTINGS.ai_meal_free_weekly_limit)).toBe(false);
  });

  /** Track each no-food rejection once while retaining the original quota timestamp */
  it("records invalid text and photos without counting either attempt twice", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const triggers = user.collection("weeklyAIMealTriggers");
    const invalid = triggers.doc("invalid");
    try {
      for (const code of ["NO_FOOD_IN_TEXT", "NO_FOOD_IN_IMAGE"]) {
        const meal = user.collection("meals").doc(randomUUID());
        const hasImage = code === "NO_FOOD_IN_IMAGE";
        await meal.set({isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: hasImage ? "" : "xyz"});
        const claim = await claimPendingAIMeal(meal, code, hasImage, "unchecked", DEFAULT_AI_SETTINGS);
        expect(claim.status).toBe("claimed");
        const updates = {isLoading: false, errors: [{code}]};
        expect(await finalizePendingAIMeal(meal, code, updates, "failed")).toEqual({finalized: true, cooldownUntil: null});
        expect(await finalizePendingAIMeal(meal, code, updates, "failed")).toEqual({finalized: false, cooldownUntil: null});
        const failed = (await triggers.doc("failed").get()).get("done");
        expect(failed).toHaveLength(hasImage ? 2 : 1);
        expect((await invalid.get()).data()).toEqual({done: failed, cooldownUntil: null});
      }
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Verify that success preserves history and blocked retries leave all counters unchanged */
  it("blocks both tiers after the fourth rejection and releases them at expiry", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const triggers = user.collection("weeklyAIMealTriggers");
    const invalid = triggers.doc("invalid");
    const loading = {isLoading: true, originalText: "xyz", metadata: {methodOfCreation: "ai"}};
    const settings = DEFAULT_AI_SETTINGS;
    try {
      const now = (await invalid.get()).readTime.toMillis();
      const history = [10, 8, 3].map((minutes) => Timestamp.fromMillis(now - minutes * 60_000));
      await invalid.set({done: history, cooldownUntil: null});
      await triggers.doc("failed").set({done: history});
      const success = user.collection("meals").doc(randomUUID());
      await success.set(loading);
      expect((await claimPendingAIMeal(success, "success", false, "unchecked", settings)).status).toBe("claimed");
      await finalizePendingAIMeal(success, "success", {isLoading: false}, "successful");
      expect((await invalid.get()).data()).toEqual({done: history, cooldownUntil: null});

      const fourth = user.collection("meals").doc(randomUUID());
      await fourth.set(loading);
      expect((await claimPendingAIMeal(fourth, "fourth", false, "unchecked", settings)).status).toBe("claimed");
      const updates = {isLoading: false, errors: [{code: "NO_FOOD_IN_TEXT"}]};
      const activation = await finalizePendingAIMeal(fourth, "fourth", updates, "failed");
      const state = await invalid.get();
      const retryAtMillis = state.get("cooldownUntil").toMillis();
      expect(activation).toEqual({finalized: true, cooldownUntil: state.get("cooldownUntil")});
      expect(state.get("done")).toHaveLength(4);
      expect(retryAtMillis).toBeGreaterThanOrEqual(now + 30 * 60_000);
      expect(retryAtMillis).toBeLessThanOrEqual(state.readTime.toMillis() + 30 * 60_000);

      const before = (await triggers.get()).docs.map((doc) => doc.data());
      for (const access of ["unchecked", "free", "subscribed"] as const) {
        const blocked = user.collection("meals").doc(randomUUID());
        await blocked.set(loading);
        expect(await claimPendingAIMeal(blocked, "blocked", false, access, settings)).toEqual({
          status: "rate-limited", code: "INVALID_INPUT_COOLDOWN", retryAtMillis,
        });
        expect((await blocked.get()).get("errors")).toEqual([{code: "INVALID_INPUT_COOLDOWN"}]);
      }
      expect((await triggers.get()).docs.map((doc) => doc.data())).toEqual(before);

      await invalid.update({cooldownUntil: state.readTime});
      const next = user.collection("meals").doc(randomUUID());
      await next.set(loading);
      expect((await claimPendingAIMeal(next, "next", false, "unchecked", settings)).status).toBe("claimed");
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Apply all three server overrides together and preserve the deadline after a refresh */
  it("uses the request settings when finalizing an invalid meal", async () => {
    const settings = parseAISettings({
      ai_meal_invalid_limit: 1,
      ai_meal_invalid_window_minutes: 20,
      ai_meal_invalid_cooldown_minutes: 45,
    });
    const user = firestore.collection("users").doc(randomUUID());
    const invalid = user.collection("weeklyAIMealTriggers").doc("invalid");
    const meal = user.collection("meals").doc(randomUUID());
    const loading = {isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "xyz"};
    try {
      const now = (await invalid.get()).readTime.toMillis();
      await invalid.set({done: [Timestamp.fromMillis(now - 17 * 60_000)], cooldownUntil: null});
      await meal.set(loading);
      expect((await claimPendingAIMeal(meal, "lease", false, "unchecked", settings)).status).toBe("claimed");
      const updates = {isLoading: false, errors: [{code: "NO_FOOD_IN_TEXT"}]};
      await finalizePendingAIMeal(meal, "lease", updates, "failed", settings);
      const state = await invalid.get();
      expect(state.get("done")).toHaveLength(2);
      const retryAtMillis = state.get("cooldownUntil").toMillis();
      expect(retryAtMillis).toBeGreaterThanOrEqual(now + 45 * 60_000);
      expect(retryAtMillis).toBeLessThanOrEqual(state.readTime.toMillis() + 45 * 60_000);

      const next = user.collection("meals").doc(randomUUID());
      await next.set(loading);
      expect(await claimPendingAIMeal(next, "next", false, "unchecked", DEFAULT_AI_SETTINGS)).toEqual({
        status: "rate-limited", code: "INVALID_INPUT_COOLDOWN", retryAtMillis,
      });
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Keep the rolling history bounded and preserve an existing cooldown */
  it("removes stale invalid attempts without resetting cooldownUntil", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const meal = user.collection("meals").doc(randomUUID());
    const invalid = user.collection("weeklyAIMealTriggers").doc("invalid");
    try {
      await meal.set({isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "xyz"});
      await claimPendingAIMeal(meal, "lease", false, "unchecked", DEFAULT_AI_SETTINGS);
      const cooldownUntil = Timestamp.fromMillis(Date.now() + 60_000);
      await invalid.set({done: [Timestamp.fromMillis(Date.now() - 16 * 60_000)], cooldownUntil});
      const updates = {isLoading: false, errors: [{code: "NO_FOOD_IN_TEXT"}]};
      await finalizePendingAIMeal(meal, "lease", updates, "failed");
      expect((await invalid.get()).data()).toEqual({done: [expect.any(Timestamp)], cooldownUntil});
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Stores each outcome once and leaves failed attempts out of the weekly allowance */
  it("moves a reserved attempt to the matching outcome document", async () => {
    const settings = parseAISettings({ai_meal_free_weekly_limit: 1});
    const user = firestore.collection("users").doc(randomUUID());
    const triggers = user.collection("weeklyAIMealTriggers");
    const failedMeal = user.collection("meals").doc(randomUUID());
    const successfulMeal = user.collection("meals").doc(randomUUID());
    const loadingMeal = {isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "Chicken salad"};

    try {
      await Promise.all([failedMeal.set(loadingMeal), successfulMeal.set(loadingMeal)]);
      expect((await claimPendingAIMeal(failedMeal, "failed-lease", false, "unchecked", settings)).status).toBe("claimed");
      expect((await triggers.doc("successful").get()).exists).toBe(false);
      expect((await triggers.doc("failed").get()).exists).toBe(false);
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([
        {mealId: failedMeal.id, claimedAt: expect.any(Timestamp)},
      ]);
      expect((await claimPendingAIMeal(successfulMeal, "success-lease", false, "unchecked", settings)).status).toBe("subscription-required");
      expect(await hasFreeAIMealAttempt(firestore, user.id, settings.ai_meal_free_weekly_limit)).toBe(true);

      expect(await finalizePendingAIMeal(failedMeal, "failed-lease", {isLoading: false}, "failed")).toEqual({finalized: true, cooldownUntil: null});
      expect(await finalizePendingAIMeal(failedMeal, "failed-lease", {isLoading: false}, "failed")).toEqual({finalized: false, cooldownUntil: null});
      expect((await triggers.doc("failed").get()).data()).toEqual({done: [expect.any(Timestamp)]});
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([]);
      expect(await hasFreeAIMealAttempt(firestore, user.id, settings.ai_meal_free_weekly_limit)).toBe(true);

      expect((await claimPendingAIMeal(successfulMeal, "success-lease", false, "unchecked", settings)).status).toBe("claimed");
      expect(await finalizePendingAIMeal(successfulMeal, "success-lease", {isLoading: false}, "successful")).toEqual({finalized: true, cooldownUntil: null});
      expect((await triggers.doc("invalid").get()).exists).toBe(false);
      const successful = await triggers.doc("successful").get();
      expect(successful.data()).toEqual({done: [expect.any(Timestamp)]});
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([]);
      expect(await hasFreeAIMealAttempt(firestore, user.id, settings.ai_meal_free_weekly_limit)).toBe(false);
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Verifies that a callable cannot restore a loading meal removed by the app */
  it("leaves a deleted meal absent when its generation finishes", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const meal = user.collection("meals").doc(randomUUID());

    try {
      await meal.set({
        isLoading: true,
        metadata: {methodOfCreation: "ai"},
        originalText: "Chicken salad",
      });
      expect((await claimPendingAIMeal(meal, "abandoned-lease", false, "unchecked", DEFAULT_AI_SETTINGS)).status).toBe("claimed");
      const claim = getAIMealGenerationClaimReference(meal);
      await meal.delete();
      expect(await finalizePendingAIMeal(meal, "abandoned-lease", {isLoading: false}, "successful")).toEqual({finalized: false, cooldownUntil: null});
      expect((await meal.get()).exists).toBe(false);
      expect((await claim.get()).exists).toBe(false);
      expect((await claim.parent.doc("failed").get()).get("done")).toHaveLength(1);
      expect((await claim.parent.doc("pending").get()).get("reservations")).toEqual([]);
    } finally {
      await firestore.recursiveDelete(user);
    }
  });

  /** Stores the error code when the description exceeds the configured limit */
  it("persists only the code for a validation error", async () => {
    const settings = parseAISettings({ai_meal_max_description_length: 3});
    const user = firestore.collection("users").doc(randomUUID());
    const meal = user.collection("meals").doc(randomUUID());

    try {
      await meal.set({
        isLoading: true,
        metadata: {methodOfCreation: "ai"},
        originalText: "Chicken salad",
      });

      expect(await claimPendingAIMeal(meal, "invalid-lease", false, "unchecked", settings))
        .toEqual({status: "invalid-input"});
      const savedMeal = await meal.get();
      expect(savedMeal.get("isLoading")).toBe(false);
      expect(savedMeal.get("errors")).toEqual([{code: "DESCRIPTION_LIMIT"}]);
    } finally {
      await firestore.recursiveDelete(user);
    }
  });
});

const textMeal = {
  text: "Chicken and rice",
  imageBase64: null,
  imageContentType: null,
};

const photoMeal = {
  ...textMeal,
  imageBase64: Buffer.from("RIFF0000WEBP").toString("base64"),
  imageContentType: "image/webp",
};

/** Exercises provider attempts without issuing paid requests */
describe("AI meal generation cost controls", () => {
  /** Checks the maximum description length before sending content */
  it("accepts the limit and rejects longer descriptions", () => {
    const text = "a".repeat(DEFAULT_AI_SETTINGS.ai_meal_max_description_length);

    expect(buildMealContentParts({...textMeal, text})).toEqual([{text}]);
    expect(() => buildMealContentParts({...textMeal, text: text + "a"})).toThrow("maximum length");
  });

  /** Keeps the successful model available for analytics */
  it.each([
    {kind: "text", input: textMeal, isUsingLiteModel: false, model: AI_FULL_MODEL},
    {kind: "photo", input: photoMeal, isUsingLiteModel: true, model: AI_LITE_MODEL},
  ])("reports the successful model for a $kind meal", async ({input, isUsingLiteModel, model}) => {
    const text = JSON.stringify({
      status: "meal",
      meal: {
        name: {en: "Chicken and rice", hr: "Piletina i riža"},
        emoji: "🍗",
        color: "#C98B62",
        nutrition,
        foods: [{
          name: {en: "Chicken", hr: "Piletina"},
          emoji: "🍗",
          color: "#C98B62",
          quantity: 150,
          unit: {en: "g", hr: "g"},
          nutrition,
        }],
        mealSummary: {
          en: "The chicken provides protein. The rice supplies most of the carbohydrates.",
          hr: "Piletina je izvor proteina. Riža daje većinu ugljikohidrata.",
          mealType: "highProtein",
        },
      },
    });
    const generateContent = vi.fn().mockResolvedValue({text} satisfies Pick<GenerateContentResponse, "text">);
    if (isUsingLiteModel) {
      generateContent.mockRejectedValueOnce(new ApiError({status: 429, message: "Busy"}));
    }

    const settings = parseAISettings({isUsingLiteModel, ai_meal_max_output_tokens: 2048});
    await expect(generateMeal(input, {generateContent}, settings)).resolves.toMatchObject({modelName: model});
    expect(generateContent).toHaveBeenCalledTimes(isUsingLiteModel ? 2 : 1);
    for (const [request] of generateContent.mock.calls) {
      expect(request.model).toBe(model);
      expect(request.config.maxOutputTokens).toBe(2048);
    }
  });

  /** Permanent request errors and missing model IDs end generation immediately */
  it.each([400, 403, 404])("stops after HTTP %i", async (status) => {
    const error = new ApiError({status, message: "Request failed"});
    const generateContent = vi.fn().mockRejectedValue(error);
    await expect(generateMeal(textMeal, {generateContent})).rejects.toBe(error);
    expect(generateContent).toHaveBeenCalledTimes(1);
  });

  /** Bound retries even when the provider remains unavailable */
  it.each([
    {kind: "text", input: textMeal},
    {kind: "photo", input: photoMeal},
  ])("retries the full model once for a failed $kind meal", async ({input}) => {
    const error = new ApiError({status: 503, message: "Service unavailable"});
    const generateContent = vi.fn().mockRejectedValue(error);

    await expect(generateMeal(input, {generateContent})).rejects.toBe(error);
    expect(generateContent.mock.calls.map(([request]) => request.model)).toEqual([AI_FULL_MODEL, AI_FULL_MODEL]);
    for (const [request] of generateContent.mock.calls) {
      expect(request.config).toMatchObject({
        httpOptions: {retryOptions: {attempts: 1}},
        mediaResolution: "MEDIA_RESOLUTION_MEDIUM",
        thinkingConfig: {thinkingLevel: "LOW"},
        maxOutputTokens: 4096,
      });
      expect(request.config.responseJsonSchema.properties.status.enum)
        .toEqual(["meal", input.imageBase64 === null ? "no_food_in_text" : "no_food_in_image"]);
    }
  });

  /** Reject invalid content without retrying */
  it.each([
    {kind: "invalid JSON", input: photoMeal, text: "invalid JSON", error: SyntaxError},
    {kind: "no food in the photo", input: photoMeal, text: '{"status":"no_food_in_image"}', error: NoFoodInImageError},
    {kind: "no food in the description", input: textMeal, text: '{"status":"no_food_in_text"}', error: NoFoodInTextError},
    {kind: "a photo response to text", input: textMeal, text: '{"status":"no_food_in_image"}', error: MealResponseError},
  ])("stops after one response classified as $kind", async ({input, text, error}) => {
    const generateContent = vi.fn().mockResolvedValue({text} satisfies Pick<GenerateContentResponse, "text">);

    await expect(generateMeal(input, {generateContent})).rejects.toThrow(error);
    expect(generateContent.mock.calls.map(([request]) => request.model)).toEqual([AI_FULL_MODEL]);
  });
});

/** Requires AI creation metadata before a loading meal can be claimed or cleaned up */
it("recognizes pending AI meals by nested creation metadata", () => {
  const aiMetadata = {methodOfCreation: "ai"};

  expect(isPendingAIMeal({isLoading: true, metadata: aiMetadata})).toBe(true);
  expect(isPendingAIMeal({isLoading: true, ...aiMetadata})).toBe(false);
  expect(isPendingAIMeal({isLoading: false, metadata: aiMetadata})).toBe(false);
  expect(isPendingAIMeal({isLoading: true, metadata: {methodOfCreation: "manual"}})).toBe(false);
});

/** Covers the quota boundaries used by the meal claim transaction */
describe("AI meal quota", () => {
  /** Report whole remaining minutes without relying on the device clock */
  it.each([[1, 1], [60_000, 1], [60_001, 2], [1_440_000, 24]])("rounds %i ms up to %i minutes", (wait, minutes) => {
    vi.stubEnv("ERROR_AI_MEAL_RATE_LIMIT_EN", "Meal limit reached");
    const now = vi.spyOn(Date, "now").mockReturnValue(1000000);
    try {
      const retryAtMillis = Date.now() + wait;
      expect(invalidInputCooldownError(retryAtMillis, "en")).toMatchObject({
        code: "resource-exhausted",
        details: {reason: "rate-limited", code: "INVALID_INPUT_COOLDOWN", retryAtMillis, remainingMinutes: minutes},
      });
    } finally {
      now.mockRestore();
      vi.unstubAllEnvs();
    }
  });

  /** Exclude the exact window boundary and preserve an active deadline across late results */
  it("starts a single cooldown for four attempts strictly newer than 15 minutes", () => {
    const now = Date.UTC(2026, 0, 5, 23);
    const latest = Timestamp.fromMillis(now);
    const history = [15, 10, 5].map((minutes) => Timestamp.fromMillis(now - minutes * 60_000));
    const third = getInvalidAIMealState(history, latest, null, now);
    expect(third.cooldownUntil).toBeNull();
    const active = getInvalidAIMealState(third.done, Timestamp.fromMillis(now - 1), null, now);
    expect(active.cooldownUntil).toEqual(Timestamp.fromMillis(now + 30 * 60_000));
    const later = getInvalidAIMealState(active.done, latest, active.cooldownUntil, now + 1000);
    expect(later.cooldownUntil).toEqual(active.cooldownUntil);
  });

  /** Keeps failed generation attempts in the rate limits and out of the free allowance */
  it("counts only successful generations toward the weekly allowance", () => {
    const now = Date.UTC(2026, 0, 8, 12);
    const failed = [20_000, 10_000, 0].map((offset) => Timestamp.fromMillis(now - offset));
    expect(getAIMealQuota([], now, failed)).toEqual({
      retainedAttempts: [],
      freeRetryAtMillis: now + 40_000,
      plusRetryAtMillis: now + 40_000,
      weeklyLimitReached: false,
    });
  });

  /** Applies a configured weekly limit to attempts already recorded this week */
  it("uses the configured free weekly allowance", () => {
    const now = Date.UTC(2026, 0, 8, 12);
    const attempts = [5, 6, 7, 8].map((day) => Timestamp.fromMillis(Date.UTC(2026, 0, day)));
    const settings = parseAISettings({ai_meal_free_weekly_limit: "4"});
    expect(getAIMealQuota(attempts.slice(0, 3), now, [], settings).weeklyLimitReached).toBe(false);
    expect(getAIMealQuota(attempts, now, [], settings).weeklyLimitReached).toBe(true);
  });

  /** Allows a fourth request exactly one minute after the oldest recent attempt */
  it("enforces a rolling minute without rounding to a clock minute", () => {
    const first = Date.UTC(2026, 0, 5, 14, 0, 30);
    const attempts = [first, first + 10_000, first + 20_000].map((time) => Timestamp.fromMillis(time));

    expect(getAIMealQuota(attempts.slice(0, 2), first + 20_000).freeRetryAtMillis).toBeNull();
    expect(getAIMealQuota(attempts, first + 59_999).freeRetryAtMillis).toBe(first + 60_000);
    expect(getAIMealQuota(attempts, first + 60_000).freeRetryAtMillis).toBeNull();
  });

  /** Allow the last attempt for each tier and reset at Zagreb midnight */
  it.each([
    {limit: 10, retry: "freeRetryAtMillis"},
    {limit: 50, retry: "plusRetryAtMillis"},
  ] as const)("enforces the $limit attempt daily limit", ({limit, retry}) => {
    const midnight = Date.UTC(2026, 0, 5, 23);
    const attempts = Array.from(
      {length: limit},
      (_, index) => Timestamp.fromMillis(midnight - (index + 2) * 60_000),
    );

    expect(getAIMealQuota(attempts.slice(1), midnight - 1)[retry]).toBeNull();
    expect(getAIMealQuota(attempts, midnight - 1)[retry]).toBe(midnight);
    expect(getAIMealQuota(attempts, midnight)).toEqual({
      retainedAttempts: attempts,
      freeRetryAtMillis: null,
      plusRetryAtMillis: null,
      weeklyLimitReached: true,
    });
  });

  /** Resets at the next local midnight even on a 23-hour or 25-hour day */
  it.each([
    ["2026-03-28T23:00:00Z", "2026-03-29T22:00:00Z"],
    ["2026-10-24T22:00:00Z", "2026-10-25T23:00:00Z"],
  ])("resets the daily limit across the transition after %s", (startsAt, resetsAt) => {
    const start = Date.parse(startsAt);
    const reset = Date.parse(resetsAt);
    const attempts = Array.from({length: 10}, (_, index) => Timestamp.fromMillis(start + index * 60_000));

    expect(getAIMealQuota(attempts, reset - 1).freeRetryAtMillis).toBe(reset);
    expect(getAIMealQuota(attempts, reset).freeRetryAtMillis).toBeNull();
  });

  /** Uses the later expiry when both limits apply across midnight */
  it("carries recent attempts across the daily reset", () => {
    const midnight = Date.UTC(2026, 0, 5, 23);
    const recentAttempts = [midnight - 30_000, midnight - 20_000, midnight - 10_000]
      .map((time) => Timestamp.fromMillis(time));
    const earlierAttempts = Array.from(
      {length: 7},
      (_, index) => Timestamp.fromMillis(midnight - (index + 2) * 60_000),
    );
    const attempts = [...earlierAttempts, ...recentAttempts];

    expect(getAIMealQuota(attempts, midnight - 1).freeRetryAtMillis).toBe(midnight + 30_000);
    expect(getAIMealQuota(attempts, midnight)).toEqual({
      retainedAttempts: attempts,
      freeRetryAtMillis: midnight + 30_000,
      plusRetryAtMillis: midnight + 30_000,
      weeklyLimitReached: true,
    });
    expect(getAIMealQuota(attempts, midnight + 30_000).freeRetryAtMillis).toBeNull();
  });

  /** Resets the free allowance Monday at midnight and counts Sunday attempts only for the rolling limit */
  it("enforces five free attempts across different days of the same Zagreb week", () => {
    const nextMonday = Date.UTC(2026, 0, 11, 23);
    const attempts = [
      Date.UTC(2026, 0, 5),
      Date.UTC(2026, 0, 6),
      Date.UTC(2026, 0, 7),
      Date.UTC(2026, 0, 8),
      nextMonday - 10_000,
    ].map((time) => Timestamp.fromMillis(time));

    expect(getAIMealQuota(attempts.slice(0, 4), nextMonday - 1).weeklyLimitReached).toBe(false);
    expect(getAIMealQuota(attempts, nextMonday - 1).weeklyLimitReached).toBe(true);
    expect(getAIMealQuota(attempts, nextMonday)).toEqual({
      retainedAttempts: [attempts[4]],
      freeRetryAtMillis: null,
      plusRetryAtMillis: null,
      weeklyLimitReached: false,
    });

    const recentAttempts = [30_000, 20_000, 10_000]
      .map((offset) => Timestamp.fromMillis(nextMonday - offset));
    expect(getAIMealQuota(recentAttempts, nextMonday)).toEqual({
      retainedAttempts: recentAttempts,
      freeRetryAtMillis: nextMonday + 30_000,
      plusRetryAtMillis: nextMonday + 30_000,
      weeklyLimitReached: false,
    });
  });
});
