import {deleteApp, initializeApp} from "firebase-admin/app";
import {Timestamp} from "firebase-admin/firestore";
import {getRemoteConfig, type RemoteConfigTemplate} from "firebase-admin/remote-config";
import {afterAll, describe, expect, it, vi} from "vitest";

import {
  cachedConfig, DEFAULT_AI_SETTINGS, fetchServerSettings, parseAISettings, readWeeklyLimit,
} from "../src/ai-remote-config";
import {buildMealContentParts, getAIMealQuota} from "../src/meal-ai";

describe("AI server parameters", () => {
  /** Invalid parameters must not silently relax the limits */
  it.each([
    {ai_meal_free_weekly_limit: "0"},
    {ai_meal_free_daily_limit: "-1"},
    {ai_meal_plus_daily_limit: "10001"},
    {ai_meal_free_daily_limit: "20", ai_meal_plus_daily_limit: "19"},
    {ai_meal_minute_limit: "1.5"},
    {ai_meal_invalid_limit: "0"},
    {ai_meal_invalid_window_minutes: "1.5"},
    {ai_meal_invalid_cooldown_minutes: "10001"},
    {ai_meal_max_description_length: "50001"},
    {ai_meal_max_output_tokens: "0"},
    {ai_daily_summary_max_output_tokens: "65537"},
    {isUsingLiteModel: "unsupported"},
  ])("rejects invalid parameters %o", (values) => {
    expect(() => parseAISettings(values)).toThrow();
  });

  /** Check configured validation and both independent rate limits */
  it("uses the evaluated server settings for a request", () => {
    expect(parseAISettings({})).toEqual(DEFAULT_AI_SETTINGS);
    const settings = parseAISettings({
      ai_meal_max_description_length: "3",
      ai_meal_minute_limit: "1",
      ai_meal_free_daily_limit: "2",
    });
    const now = Date.UTC(2026, 0, 7, 12);
    const recent = Timestamp.fromMillis(now - 1000);
    const older = Timestamp.fromMillis(now - 120000);
    expect(getAIMealQuota([], now, [recent], settings).freeRetryAtMillis).toBe(now + 59000);
    expect(getAIMealQuota([older], now, [recent], settings).freeRetryAtMillis).toBe(Date.UTC(2026, 0, 7, 23));
    expect(() => buildMealContentParts({
      text: "rice", imageBase64: null, imageContentType: null,
    }, settings.ai_meal_max_description_length)).toThrow();
  });

  /** Accept SDK strings and native defaults without treating "false" as truthy */
  it.each([true, false, "true", "false"])("parses the model flag %s", (value) => {
    expect(parseAISettings({isUsingLiteModel: value}).isUsingLiteModel).toBe(String(value) === "true");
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
      isUsingLiteModel: {defaultValue: {value: "true"}},
      ai_meal_free_weekly_limit: {defaultValue: {value: "999"}},
      ai_meal_free_daily_limit: {defaultValue: {value: "12"}},
      ai_meal_plus_daily_limit: {defaultValue: {value: "60"}},
      ai_meal_invalid_limit: {defaultValue: {value: "2"}},
      ai_meal_invalid_window_minutes: {defaultValue: {value: "20"}},
      ai_meal_invalid_cooldown_minutes: {defaultValue: {value: "45"}},
      ai_meal_minute_limit: {defaultValue: {value: "2"}},
      ai_meal_max_output_tokens: {defaultValue: {value: "2048"}},
      ai_daily_summary_max_output_tokens: {defaultValue: {value: "1024"}},
    }});
    const load = vi.spyOn(remote, "getServerTemplate").mockResolvedValue(template);
    try {
      expect(await fetchServerSettings(remote)).toEqual({
        ...DEFAULT_AI_SETTINGS,
        isUsingLiteModel: true,
        ai_meal_free_daily_limit: 12,
        ai_meal_plus_daily_limit: 60,
        ai_meal_invalid_limit: 2,
        ai_meal_invalid_window_minutes: 20,
        ai_meal_invalid_cooldown_minutes: 45,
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
