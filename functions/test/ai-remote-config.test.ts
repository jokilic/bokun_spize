import {deleteApp, initializeApp} from "firebase-admin/app";
import {Timestamp} from "firebase-admin/firestore";
import {getRemoteConfig, type RemoteConfigTemplate} from "firebase-admin/remote-config";
import {afterAll, describe, expect, it, vi} from "vitest";

import {AI_MODEL_NAMES, generateWithAIModelFallback} from "../src/ai-config";
import {
  cachedConfig, DEFAULT_AI_SETTINGS, fetchServerSettings, parseAISettings, readWeeklyLimit,
} from "../src/ai-remote-config";
import {buildMealContentParts, getAIMealQuota} from "../src/meal-ai";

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

describe("direct Remote Config reads", () => {
  const app = initializeApp({projectId: "demo-ai-config"}, "ai-settings-tests");

  /** Release the local Admin SDK app */
  afterAll(async () => {
    await deleteApp(app);
  });

  /** Read the same value before and after grouping parameters in the console */
  it("uses the global client allowance", () => {
    const parameters = {ai_meal_free_weekly_limit: {defaultValue: {value: "9"}}};
    const template: RemoteConfigTemplate = {etag: "test", conditions: [], parameters, parameterGroups: {}};
    expect(readWeeklyLimit(template)).toBe(9);
    expect(readWeeklyLimit({...template, parameters: {}, parameterGroups: {meals: {parameters}}})).toBe(9);
    expect(readWeeklyLimit({...template, parameters: {}})).toBe(DEFAULT_AI_SETTINGS.ai_meal_free_weekly_limit);
  });

  /** Ignore an unrelated weekly key in the server template */
  it("evaluates only server-specific keys from the server template", async () => {
    const remote = getRemoteConfig(app);
    const template = remote.initServerTemplate({defaultConfig: DEFAULT_AI_SETTINGS});
    template.set({etag: "test", conditions: [], parameters: {
      ai_meal_free_weekly_limit: {defaultValue: {value: "999"}},
      ai_meal_minute_limit: {defaultValue: {value: "2"}},
      ai_meal_max_output_tokens: {defaultValue: {value: "2048"}},
      ai_daily_summary_max_output_tokens: {defaultValue: {value: "1024"}},
    }});
    const load = vi.spyOn(remote, "getServerTemplate").mockResolvedValue(template);
    try {
      expect(await fetchServerSettings(remote)).toEqual({
        ...DEFAULT_AI_SETTINGS,
        ai_meal_minute_limit: 2,
        ai_meal_max_output_tokens: 2048,
        ai_daily_summary_max_output_tokens: 1024,
      });
      expect(load.mock.calls[0]?.[0]?.defaultConfig).not.toHaveProperty("ai_meal_free_weekly_limit");
    } finally {
      load.mockRestore();
    }
  });

  /** Reuse one fetch and recover after an outage without database writes */
  it("shares concurrent requests and retains the last valid value", async () => {
    vi.useFakeTimers();
    try {
      const load = vi.fn().mockResolvedValueOnce(9).mockRejectedValueOnce(new Error("offline")).mockResolvedValueOnce(7);
      const read = cachedConfig("test", 5, load);
      expect(await Promise.all([read(), read()])).toEqual([9, 9]);
      expect(await read()).toBe(9);
      expect(load).toHaveBeenCalledTimes(1);
      vi.advanceTimersByTime(60000);
      expect(await read()).toBe(9);
      vi.advanceTimersByTime(60000);
      expect(await read()).toBe(7);
      expect(load).toHaveBeenCalledTimes(3);
    } finally {
      vi.useRealTimers();
    }
  });
});
