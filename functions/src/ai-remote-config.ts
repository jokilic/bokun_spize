import {getRemoteConfig, type RemoteConfigTemplate} from "firebase-admin/remote-config";
import * as logger from "firebase-functions/logger";

/** Only the client template publishes the global weekly allowance */
export const WEEKLY_LIMIT_KEY = "ai_meal_free_weekly_limit";

/** Local defaults used before the first successful fetch */
export const DEFAULT_AI_SETTINGS = {
  ai_meal_free_weekly_limit: 5,
  ai_meal_minute_limit: 3,
  ai_meal_free_daily_limit: 10,
  ai_meal_plus_daily_limit: 50,
  ai_meal_invalid_limit: 3,
  ai_meal_invalid_window_minutes: 15,
  ai_meal_invalid_cooldown_minutes: 30,
  ai_meal_max_description_length: 2000,
  ai_meal_max_output_tokens: 4096,
  ai_daily_summary_max_output_tokens: 4096,
  isUsingLiteModel: false,
};

export type AISettings = Readonly<typeof DEFAULT_AI_SETTINGS>;

/** Reject a malformed release before it can replace the active settings */
export function parseAISettings(values: Record<string, unknown>): AISettings {
  /** Accept only whole decimal values within the supported range */
  function integer(key: keyof AISettings, maximum: number): number {
    const raw = String(values[key] ?? DEFAULT_AI_SETTINGS[key]).trim();
    const number = Number(raw);
    if (!/^\d+$/.test(raw) || !Number.isSafeInteger(number) || number < 1 || number > maximum) {
      throw new Error(`Invalid AI setting: ${key}`);
    }
    return number;
  }

  const freeDailyLimit = integer("ai_meal_free_daily_limit", 10000);
  const plusDailyLimit = integer("ai_meal_plus_daily_limit", 10000);
  if (plusDailyLimit < freeDailyLimit) {
    throw new Error("Plus daily limit must be at least the free daily limit");
  }

  const lite = values.isUsingLiteModel ?? DEFAULT_AI_SETTINGS.isUsingLiteModel;
  if (typeof lite !== "boolean" && lite !== "true" && lite !== "false") {
    throw new Error("Invalid AI setting: isUsingLiteModel");
  }

  return {
    ai_meal_free_weekly_limit: integer("ai_meal_free_weekly_limit", 10000),
    ai_meal_minute_limit: integer("ai_meal_minute_limit", 10000),
    ai_meal_free_daily_limit: freeDailyLimit,
    ai_meal_plus_daily_limit: plusDailyLimit,
    ai_meal_invalid_limit: integer("ai_meal_invalid_limit", 10000),
    ai_meal_invalid_window_minutes: integer("ai_meal_invalid_window_minutes", 10000),
    ai_meal_invalid_cooldown_minutes: integer("ai_meal_invalid_cooldown_minutes", 10000),
    ai_meal_max_description_length: integer("ai_meal_max_description_length", 50000),
    ai_meal_max_output_tokens: integer("ai_meal_max_output_tokens", 65536),
    ai_daily_summary_max_output_tokens: integer("ai_daily_summary_max_output_tokens", 65536),
    isUsingLiteModel: lite === true || lite === "true",
  };
}

/** Find the global value whether or not the parameter belongs to a console group */
export function readWeeklyLimit(template: RemoteConfigTemplate): number {
  const parameter = template.parameters[WEEKLY_LIMIT_KEY] ??
    Object.values(template.parameterGroups).map((group) => group.parameters[WEEKLY_LIMIT_KEY]).find(Boolean);
  const value = parameter?.defaultValue;
  return parseAISettings({
    [WEEKLY_LIMIT_KEY]: value && "value" in value ? value.value : undefined,
  }).ai_meal_free_weekly_limit;
}

/** Keep server-only settings independent of the client template */
export async function fetchServerSettings(remote = getRemoteConfig()) {
  const {ai_meal_free_weekly_limit, ...defaults} = DEFAULT_AI_SETTINGS;
  const template = await remote.getServerTemplate({defaultConfig: defaults});
  const config = template.evaluate();
  const values = Object.fromEntries(Object.keys(defaults).map((key) => [key, config.getString(key)]));
  return parseAISettings(values);
}

/** Coalesce concurrent reads per function instance and retain the last valid result on failure */
export function cachedConfig<T>(name: string, fallback: T, fetchValue: () => Promise<T>): () => Promise<T> {
  let value = fallback;
  let expiresAt = 0;
  let pending: Promise<T> | undefined;

  /** Refresh on demand at most once per minute */
  return async () => {
    if (Date.now() < expiresAt) {
      return value;
    }
    pending ??= Promise.resolve().then(fetchValue).then((result) => {
      value = result;
      return value;
    }).catch((error) => {
      logger.warn("Remote Config refresh failed", {name, message: error instanceof Error ? error.message : "unknown"});
      return value;
    }).finally(() => {
      expiresAt = Date.now() + 60_000;
      pending = undefined;
    });
    return pending;
  };
}

/** Resolve the same global client parameter that Flutter uses without trusting caller input */
export const getWeeklyLimit = cachedConfig(WEEKLY_LIMIT_KEY, DEFAULT_AI_SETTINGS.ai_meal_free_weekly_limit,
  async () => readWeeklyLimit(await getRemoteConfig().getTemplate()));

/** Daily summaries need only the server template */
export const getServerSettings = cachedConfig("server", DEFAULT_AI_SETTINGS, fetchServerSettings);

/** Capture one settings snapshot for every stage of a meal request */
export async function getMealSettings(): Promise<AISettings> {
  const [settings, limit] = await Promise.all([getServerSettings(), getWeeklyLimit()]);
  return {...settings, ai_meal_free_weekly_limit: limit};
}
