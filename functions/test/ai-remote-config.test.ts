import {deleteApp, initializeApp} from "firebase-admin/app";
import {getFirestore, Timestamp} from "firebase-admin/firestore";
import {getRemoteConfig} from "firebase-admin/remote-config";
import {afterAll, describe, expect, it, vi} from "vitest";

import {AI_MODEL_NAMES, generateWithAIModelFallback} from "../src/ai-config";
import {
  AI_ALLOWANCE_PATH, AI_SETTINGS_PATH, DEFAULT_AI_SETTINGS, parseAISettings, syncAISettings,
} from "../src/ai-remote-config";
import {buildMealContentParts, getAIMealQuota, getRemainingFreeAIMeals} from "../src/meal-ai";

describe("AI server parameters", () => {
  /** Invalid parameters must not silently relax the limits */
  it.each([
    {ai_meal_free_weekly_limit: "0"},
    {ai_meal_daily_limit: "-1"},
    {ai_meal_minute_limit: "1.5"},
    {ai_meal_max_description_length: "50001"},
    {ai_meal_max_output_tokens: "0"},
    {ai_daily_summary_max_output_tokens: "65537"},
    {ai_model: "unsupported"},
  ])("rejects invalid parameters %o", (values) => {
    expect(() => parseAISettings(values)).toThrow();
  });

  /** Check configured validation and both independent rate limits */
  it("uses the evaluated server settings for a request", () => {
    expect(parseAISettings({})).toEqual(DEFAULT_AI_SETTINGS);
    const settings = parseAISettings({
      ai_meal_max_description_length: "3",
      ai_meal_minute_limit: "1",
      ai_meal_daily_limit: "2",
    });
    const now = Date.UTC(2026, 0, 7, 12);
    const recent = Timestamp.fromMillis(now - 1000);
    const older = Timestamp.fromMillis(now - 120000);
    expect(getAIMealQuota([], now, [recent], settings).retryAtMillis).toBe(now + 59000);
    expect(getAIMealQuota([older], now, [recent], settings).retryAtMillis).toBe(Date.UTC(2026, 0, 7, 23));
    expect(() => buildMealContentParts({
      text: "rice", imageBase64: null, imageContentType: null,
    }, settings.ai_meal_max_description_length)).toThrow();
  });

  /** Keep the existing fallback order without attempting the preferred model twice */
  it("tries the selected model first", async () => {
    const attempt = vi.fn().mockRejectedValue(new Error("failure"));
    const preferred = AI_MODEL_NAMES[2];
    await expect(generateWithAIModelFallback(attempt, undefined, preferred)).rejects.toThrow("failure");
    expect(attempt.mock.calls.map(([model]) => model)).toEqual([
      preferred, ...AI_MODEL_NAMES.filter((model) => model !== preferred),
    ]);
  });
});

describe.skipIf(!process.env.FIRESTORE_EMULATOR_HOST)("AI settings activation", () => {
  const app = initializeApp({projectId: "demo-ai-config"}, "ai-settings-tests");
  const firestore = getFirestore(app);

  /** Release the emulator client */
  afterAll(async () => {
    await firestore.terminate();
    await deleteApp(app);
  });

  /** Use the real Admin SDK evaluator with a local server template */
  it("shares the allowance, avoids redundant writes and retains the last valid release", async () => {
    const remote = getRemoteConfig(app);
    const template = remote.initServerTemplate({defaultConfig: DEFAULT_AI_SETTINGS});
    template.set({etag: "test", conditions: [], parameters: {
      ai_meal_free_weekly_limit: {defaultValue: {value: "9"}},
      ai_meal_minute_limit: {defaultValue: {value: "2"}},
      ai_meal_max_output_tokens: {defaultValue: {value: "2048"}},
      ai_daily_summary_max_output_tokens: {defaultValue: {value: "1024"}},
    }});
    const load = vi.spyOn(remote, "getServerTemplate").mockResolvedValue(template);
    try {
      await syncAISettings(firestore, remote);
      const allowance = await firestore.doc(AI_ALLOWANCE_PATH).get();
      expect(allowance.data()).toEqual({ai_meal_free_weekly_limit: 9});
      expect(await getRemainingFreeAIMeals(firestore, "test")).toBe(9);
      const server = await firestore.doc(AI_SETTINGS_PATH).get();
      expect(server.data()).not.toHaveProperty("ai_meal_free_weekly_limit");
      expect(server.get("ai_meal_minute_limit")).toBe(2);
      expect(server.get("ai_meal_max_output_tokens")).toBe(2048);
      expect(server.get("ai_daily_summary_max_output_tokens")).toBe(1024);
      await syncAISettings(firestore, remote);
      expect((await firestore.doc(AI_ALLOWANCE_PATH).get()).updateTime).toEqual(allowance.updateTime);
      load.mockRejectedValue(new Error("unavailable"));
      await expect(syncAISettings(firestore, remote)).rejects.toThrow("unavailable");
      expect(await getRemainingFreeAIMeals(firestore, "test")).toBe(9);
    } finally {
      load.mockRestore();
    }
  });
});
