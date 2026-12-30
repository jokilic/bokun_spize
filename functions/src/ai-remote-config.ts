import {type Firestore} from "firebase-admin/firestore";
import {getRemoteConfig} from "firebase-admin/remote-config";
import {isDeepStrictEqual} from "node:util";

import {AI_MODEL_NAMES, type AIModelName} from "./ai-config.ts";

/** Only the allowance document can be read by signed-in clients */
export const AI_ALLOWANCE_PATH = "appConfig/aiMealAllowance";
export const AI_SETTINGS_PATH = "serverConfig/ai";

/** Defaults for missing server template parameters and initial provisioning */
export const DEFAULT_AI_SETTINGS = {
  ai_meal_free_weekly_limit: 5,
  ai_meal_minute_limit: 3,
  ai_meal_daily_limit: 25,
  ai_meal_max_description_length: 2000,
  ai_meal_max_output_tokens: 4096,
  ai_daily_summary_max_output_tokens: 4096,
  ai_model: AI_MODEL_NAMES[0] as AIModelName,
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

  const model = AI_MODEL_NAMES.find((name) => name === (values.ai_model ?? DEFAULT_AI_SETTINGS.ai_model));
  if (!model) {
    throw new Error("Unsupported ai_model");
  }

  return {
    ai_meal_free_weekly_limit: integer("ai_meal_free_weekly_limit", 10000),
    ai_meal_minute_limit: integer("ai_meal_minute_limit", 10000),
    ai_meal_daily_limit: integer("ai_meal_daily_limit", 10000),
    ai_meal_max_description_length: integer("ai_meal_max_description_length", 50000),
    ai_meal_max_output_tokens: integer("ai_meal_max_output_tokens", 65536),
    ai_daily_summary_max_output_tokens: integer("ai_daily_summary_max_output_tokens", 65536),
    ai_model: model,
  };
}

/** Publish a consistent snapshot without waking client listeners on unchanged polls */
export async function publishAISettings(firestore: Firestore, settings: AISettings, initializeOnly = false): Promise<void> {
  const {ai_meal_free_weekly_limit, ...server} = settings;
  const allowance = {ai_meal_free_weekly_limit};
  const publicRef = firestore.doc(AI_ALLOWANCE_PATH);
  const serverRef = firestore.doc(AI_SETTINGS_PATH);
  await firestore.runTransaction(async (transaction) => {
    const [currentAllowance, currentServer] = await transaction.getAll(publicRef, serverRef);
    if (!currentAllowance?.exists || (!initializeOnly && !isDeepStrictEqual(currentAllowance.data(), allowance))) {
      transaction.set(publicRef, allowance);
    }
    if (!currentServer?.exists || (!initializeOnly && !isDeepStrictEqual(currentServer.data(), server))) {
      transaction.set(serverRef, server);
    }
  });
}

/** Evaluate one global server template and retain the last good release on failure */
export async function syncAISettings(firestore: Firestore, remote = getRemoteConfig()): Promise<void> {
  try {
    const template = await remote.getServerTemplate({defaultConfig: DEFAULT_AI_SETTINGS});
    const config = template.evaluate();
    const values = Object.fromEntries(Object.keys(DEFAULT_AI_SETTINGS).map((key) => [key, config.getString(key)]));
    await publishAISettings(firestore, parseAISettings(values));
  } catch (error) {
    await publishAISettings(firestore, DEFAULT_AI_SETTINGS, true);
    throw error;
  }
}
