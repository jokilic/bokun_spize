import {ApiError, type GenerateContentResponse} from "@google/genai";
import {randomUUID} from "node:crypto";
import {deleteApp, initializeApp} from "firebase-admin/app";
import {type Firestore, getFirestore, Timestamp} from "firebase-admin/firestore";
import {afterAll, describe, expect, it, vi} from "vitest";

import {
  buildMealContentParts,
  claimPendingAIMeal,
  failExpiredAIMealRequest,
  finalizePendingAIMeal,
  generateMeal,
  getAIMealGenerationClaimReference,
  getAIMealQuota,
  hasFreeAIMealAttempt,
  isPendingAIMeal,
  MAX_AI_MEAL_DESCRIPTION_LENGTH,
  MEAL_AI_PRIMARY_MODEL,
  MEAL_AI_TEXT_FALLBACK_MODEL,
  NoFoodInImageError,
  parseAIMealCallableInput,
  parseGeneratedMeal,
  publishAIMealAllowanceSettings,
} from "../src/meal-ai";

const nutrition = {
  calories: 420,
  protein: 30,
  carbs: 35,
  fat: 18,
};

describe("localized AI meals", () => {
  it.each(["highProtein", null])("parses bilingual meal text with meal type %s", (mealType) => {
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
    }));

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

  it("rejects an image classified as containing no food or drink", () => {
    expect(() => parseGeneratedMeal(JSON.stringify({
      status: "no_food_in_image",
    }))).toThrow(NoFoodInImageError);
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
});

describe.skipIf(process.env.FIRESTORE_EMULATOR_HOST === undefined)("AI meal outcome storage", () => {
  const app = initializeApp({projectId: "demo-ai-meal-outcomes"}, "ai-meal-outcome-tests");
  const firestore = getFirestore(app);

  /** Releases the Firestore emulator client */
  afterAll(async () => {
    await firestore.terminate();
    await deleteApp(app);
  });

  /** Stores each outcome once and leaves failed attempts out of the weekly allowance */
  it("moves a reserved attempt to the matching outcome document", async () => {
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT_ENABLED", "true");
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT", "1");
    const user = firestore.collection("users").doc(randomUUID());
    const triggers = user.collection("weeklyAIMealTriggers");
    const failedMeal = user.collection("meals").doc(randomUUID());
    const successfulMeal = user.collection("meals").doc(randomUUID());
    const loadingMeal = {isLoading: true, metadata: {methodOfCreation: "ai"}, originalText: "Chicken salad"};

    try {
      await Promise.all([failedMeal.set(loadingMeal), successfulMeal.set(loadingMeal)]);
      expect((await claimPendingAIMeal(failedMeal, "failed-lease", "en", false, "unchecked")).status).toBe("claimed");
      expect((await triggers.doc("successful").get()).exists).toBe(false);
      expect((await triggers.doc("failed").get()).exists).toBe(false);
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([
        {mealId: failedMeal.id, claimedAt: expect.any(Timestamp)},
      ]);
      expect((await claimPendingAIMeal(successfulMeal, "success-lease", "en", false, "unchecked")).status).toBe("subscription-required");
      expect(await hasFreeAIMealAttempt(firestore, user.id)).toBe(true);

      expect(await finalizePendingAIMeal(failedMeal, "failed-lease", {isLoading: false}, "failed")).toBe(true);
      expect(await finalizePendingAIMeal(failedMeal, "failed-lease", {isLoading: false}, "failed")).toBe(false);
      expect((await triggers.doc("failed").get()).data()).toEqual({done: [expect.any(Timestamp)]});
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([]);
      expect(await hasFreeAIMealAttempt(firestore, user.id)).toBe(true);

      expect((await claimPendingAIMeal(successfulMeal, "success-lease", "en", false, "unchecked")).status).toBe("claimed");
      expect(await finalizePendingAIMeal(successfulMeal, "success-lease", {isLoading: false}, "successful")).toBe(true);
      const successful = await triggers.doc("successful").get();
      expect(successful.data()).toEqual({done: [expect.any(Timestamp)]});
      expect((await triggers.doc("pending").get()).get("reservations")).toEqual([]);
      expect(await hasFreeAIMealAttempt(firestore, user.id)).toBe(false);
    } finally {
      vi.unstubAllEnvs();
      await firestore.recursiveDelete(user);
    }
  });

  /** Releases the slot for an interrupted generation and records its failure once */
  it("records abandoned leased requests as failures", async () => {
    const user = firestore.collection("users").doc(randomUUID());
    const meal = user.collection("meals").doc(randomUUID());
    const cutoff = Timestamp.fromMillis(Date.now() - 1000);

    try {
      await meal.set({
        isLoading: true,
        metadata: {methodOfCreation: "ai"},
        originalText: "Chicken salad",
        aiGenerationRequestedAt: cutoff,
      });
      expect((await claimPendingAIMeal(meal, "abandoned-lease", "en", false, "unchecked")).status).toBe("claimed");
      const claim = getAIMealGenerationClaimReference(meal);
      expect(await failExpiredAIMealRequest(meal, cutoff)).toBe(false);
      await claim.update({expiresAt: cutoff});

      expect(await failExpiredAIMealRequest(meal, cutoff)).toBe(true);
      expect(await failExpiredAIMealRequest(meal, cutoff)).toBe(false);
      expect((await claim.get()).exists).toBe(false);
      expect((await claim.parent.doc("failed").get()).get("done")).toHaveLength(1);
      expect((await claim.parent.doc("pending").get()).get("reservations")).toEqual([]);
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
    const text = "a".repeat(MAX_AI_MEAL_DESCRIPTION_LENGTH);

    expect(buildMealContentParts({...textMeal, text})).toEqual([{text}]);
    expect(() => buildMealContentParts({...textMeal, text: text + "a"})).toThrow("maximum length");
  });

  /** Keeps the attempt and model available for analytics after a successful generation */
  it.each([
    {attempt: 1, modelName: MEAL_AI_PRIMARY_MODEL},
    {attempt: 2, modelName: MEAL_AI_TEXT_FALLBACK_MODEL},
  ])("reports the successful model on attempt $attempt", async ({attempt, modelName}) => {
    const text = JSON.stringify({
      status: "meal",
      meal: {
        name: {en: "Chicken and rice", hr: "Piletina i riža"},
        emoji: "🍗",
        color: "#C98B62",
        nutrition,
        foods: [],
        mealSummary: {
          en: "The chicken provides protein. The rice supplies most of the carbohydrates.",
          hr: "Piletina je izvor proteina. Riža daje većinu ugljikohidrata.",
          mealType: "highProtein",
        },
      },
    });
    const generateContent = vi.fn().mockResolvedValue({text} satisfies Pick<GenerateContentResponse, "text">);
    if (attempt === 2) {
      generateContent.mockRejectedValueOnce(new ApiError({status: 503, message: "Service unavailable"}));
    }

    vi.useFakeTimers();
    try {
      const result = expect(generateMeal(textMeal, {generateContent}))
        .resolves.toMatchObject({attempt, modelName});

      await vi.runAllTimersAsync();
      await result;
    } finally {
      vi.useRealTimers();
    }
  });

  /** Prevents SDK retries from multiplying the two model calls */
  it.each([
    {kind: "text", input: textMeal, fallback: MEAL_AI_TEXT_FALLBACK_MODEL},
    {kind: "photo", input: photoMeal, fallback: MEAL_AI_PRIMARY_MODEL},
  ])("makes at most two calls for a $kind meal", async ({input, fallback}) => {
    vi.useFakeTimers();
    try {
      const error = new ApiError({status: 503, message: "Service unavailable"});
      const generateContent = vi.fn().mockRejectedValue(error);
      const result = expect(generateMeal(input, {generateContent})).rejects.toBe(error);

      await vi.advanceTimersByTimeAsync(999);
      expect(generateContent).toHaveBeenCalledTimes(1);

      await vi.runAllTimersAsync();
      await result;
      expect(generateContent.mock.calls.map(([request]) => request.model)).toEqual([
        MEAL_AI_PRIMARY_MODEL,
        fallback,
      ]);
      for (const [request] of generateContent.mock.calls) {
        expect(request.config).toMatchObject({
          httpOptions: {retryOptions: {attempts: 1}},
          mediaResolution: "MEDIA_RESOLUTION_MEDIUM",
          thinkingConfig: {thinkingLevel: "MINIMAL"},
          maxOutputTokens: 4096,
        });
      }
    } finally {
      vi.useRealTimers();
    }
  });

  /** Ends a failed request when the provider reports a permanent error */
  it("does not retry permanent API errors", async () => {
    const error = new ApiError({status: 400, message: "Invalid request"});
    const generateContent = vi.fn().mockRejectedValue(error);

    await expect(generateMeal(textMeal, {generateContent})).rejects.toBe(error);
    expect(generateContent).toHaveBeenCalledTimes(1);
  });

  /** Ends the request after a received response fails meal validation */
  it.each([
    {kind: "invalid JSON", text: "invalid JSON", error: SyntaxError},
    {kind: "no food", text: '{"status":"no_food_in_image"}', error: NoFoodInImageError},
  ])("does not retry a response classified as $kind", async ({text, error}) => {
    const generateContent = vi.fn().mockResolvedValue({text} satisfies Pick<GenerateContentResponse, "text">);

    await expect(generateMeal(photoMeal, {generateContent})).rejects.toThrow(error);
    expect(generateContent).toHaveBeenCalledTimes(1);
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
  /** Keeps failed generation attempts in the rate limits and out of the free allowance */
  it("counts only successful generations toward the weekly allowance", () => {
    const now = Date.UTC(2026, 0, 8, 12);
    const failed = [20_000, 10_000, 0].map((offset) => Timestamp.fromMillis(now - offset));
    expect(getAIMealQuota([], now, failed)).toEqual({
      retainedAttempts: [],
      retryAtMillis: now + 40_000,
      weeklyLimitReached: false,
    });
  });

  /** Applies a configured weekly limit to attempts already recorded this week */
  it("uses the configured free weekly allowance", () => {
    const now = Date.UTC(2026, 0, 8, 12);
    const attempts = [5, 6, 7, 8].map((day) => Timestamp.fromMillis(Date.UTC(2026, 0, day)));
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT", "4");

    try {
      expect(getAIMealQuota(attempts.slice(0, 3), now).weeklyLimitReached).toBe(false);
      expect(getAIMealQuota(attempts, now).weeklyLimitReached).toBe(true);
    } finally {
      vi.unstubAllEnvs();
    }
  });

  /** Replaces a previously published null limit while enforcement is disabled */
  it("publishes the configured limit when weekly enforcement is disabled", async () => {
    const get = vi.fn().mockResolvedValue({data: () => ({weeklyLimit: null})});
    const set = vi.fn();
    const doc = vi.fn().mockReturnValue({get, set});
    const collection = vi.fn().mockReturnValue({doc});
    const firestore = {collection} as unknown as Firestore;
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT_ENABLED", "false");
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT", "4");

    try {
      await publishAIMealAllowanceSettings(firestore);
      expect(collection).toHaveBeenCalledWith("appSettings");
      expect(doc).toHaveBeenCalledWith("aiMealAllowance");
      expect(set).toHaveBeenCalledWith({weeklyLimit: 4});
    } finally {
      vi.unstubAllEnvs();
    }
  });

  /** Bypasses the paywall check and preserves usage and the shorter rate limits */
  it("disables only the weekly allowance", async () => {
    const now = Date.UTC(2026, 0, 8, 12);
    const attempts = [now - 20_000, now - 10_000, now].map((time) => Timestamp.fromMillis(time));
    const dailyAttempts = Array.from({length: 25}, (_, index) => Timestamp.fromMillis(now - (index + 2) * 60_000));
    const collection = vi.fn();
    const firestore = {collection} as unknown as Firestore;
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT_ENABLED", "false");
    vi.stubEnv("AI_MEAL_FREE_WEEKLY_LIMIT", "1");

    try {
      expect(getAIMealQuota(attempts, now)).toEqual({
        retainedAttempts: attempts,
        retryAtMillis: now + 40_000,
        weeklyLimitReached: false,
      });
      expect(getAIMealQuota(attempts, now + 60_000).weeklyLimitReached).toBe(false);
      expect(getAIMealQuota(dailyAttempts, now).retryAtMillis).toBe(Date.UTC(2026, 0, 9));
      await expect(hasFreeAIMealAttempt(firestore, "userId")).resolves.toBe(true);
      expect(collection).not.toHaveBeenCalled();
    } finally {
      vi.unstubAllEnvs();
    }
  });

  /** Allows a fourth request exactly one minute after the oldest recent attempt */
  it("enforces a rolling minute without rounding to a clock minute", () => {
    const first = Date.UTC(2026, 0, 5, 14, 0, 30);
    const attempts = [first, first + 10_000, first + 20_000].map((time) => Timestamp.fromMillis(time));

    expect(getAIMealQuota(attempts.slice(0, 2), first + 20_000).retryAtMillis).toBeNull();
    expect(getAIMealQuota(attempts, first + 59_999).retryAtMillis).toBe(first + 60_000);
    expect(getAIMealQuota(attempts, first + 60_000).retryAtMillis).toBeNull();
  });

  /** Allows the 25th request and resets the daily count at UTC midnight */
  it("enforces the UTC daily limit", () => {
    const midnight = Date.UTC(2026, 0, 6);
    const attempts = Array.from(
      {length: 25},
      (_, index) => Timestamp.fromMillis(midnight - (index + 2) * 60_000),
    );

    expect(getAIMealQuota(attempts.slice(1), midnight - 1).retryAtMillis).toBeNull();
    expect(getAIMealQuota(attempts, midnight - 1).retryAtMillis).toBe(midnight);
    expect(getAIMealQuota(attempts, midnight)).toEqual({
      retainedAttempts: attempts,
      retryAtMillis: null,
      weeklyLimitReached: true,
    });
  });

  /** Uses the later expiry when both limits apply across midnight */
  it("carries recent attempts across the daily reset", () => {
    const midnight = Date.UTC(2026, 0, 6);
    const recentAttempts = [midnight - 30_000, midnight - 20_000, midnight - 10_000]
      .map((time) => Timestamp.fromMillis(time));
    const earlierAttempts = Array.from(
      {length: 22},
      (_, index) => Timestamp.fromMillis(midnight - (index + 2) * 60_000),
    );
    const attempts = [...earlierAttempts, ...recentAttempts];

    expect(getAIMealQuota(attempts, midnight - 1).retryAtMillis).toBe(midnight + 30_000);
    expect(getAIMealQuota(attempts, midnight)).toEqual({
      retainedAttempts: attempts,
      retryAtMillis: midnight + 30_000,
      weeklyLimitReached: true,
    });
    expect(getAIMealQuota(attempts, midnight + 30_000).retryAtMillis).toBeNull();
  });

  /** Resets the free allowance Monday at midnight and counts Sunday attempts only for the rolling limit */
  it("enforces three free attempts across different days of the same UTC week", () => {
    const nextMonday = Date.UTC(2026, 0, 12);
    const attempts = [
      Date.UTC(2026, 0, 5),
      Date.UTC(2026, 0, 8),
      nextMonday - 10_000,
    ].map((time) => Timestamp.fromMillis(time));

    expect(getAIMealQuota(attempts.slice(0, 2), nextMonday - 1).weeklyLimitReached).toBe(false);
    expect(getAIMealQuota(attempts, nextMonday - 1).weeklyLimitReached).toBe(true);
    expect(getAIMealQuota(attempts, nextMonday)).toEqual({
      retainedAttempts: [attempts[2]],
      retryAtMillis: null,
      weeklyLimitReached: false,
    });

    const recentAttempts = [30_000, 20_000, 10_000]
      .map((offset) => Timestamp.fromMillis(nextMonday - offset));
    expect(getAIMealQuota(recentAttempts, nextMonday)).toEqual({
      retainedAttempts: recentAttempts,
      retryAtMillis: nextMonday + 30_000,
      weeklyLimitReached: false,
    });
  });
});
