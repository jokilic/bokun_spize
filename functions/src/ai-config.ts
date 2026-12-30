import { ThinkingLevel } from "@google/genai";

/** Thinking level for all models and generation requests */
export const AI_THINKING_LEVEL = ThinkingLevel.LOW;

/** Ordered Gemini models for all AI generation requests */
export const AI_MODEL_NAMES = [
  "gemini-3.8-flash",
  "gemini-3.7-flash",
  "gemini-3.6-flash",
  "gemini-3.5-flash",
  "gemini-3.5-flash-lite",
  "gemini-3.1-flash-lite",
] as const;

export type AIModelName = typeof AI_MODEL_NAMES[number];

/** Attempts each model in order and returns the first validated result */
export async function generateWithAIModelFallback<Result>(
  attempt: (model: AIModelName) => Promise<Result>,
  onFailure?: (model: AIModelName, error: unknown) => void,
  preferredModel: AIModelName = AI_MODEL_NAMES[0],
): Promise<Result> {
  let lastError: unknown;

  const models = [preferredModel, ...AI_MODEL_NAMES.filter((model) => model !== preferredModel)];
  for (const model of models) {
    try {
      return await attempt(model);
    } catch (error) {
      lastError = error;
      onFailure?.(model, error);
    }
  }

  throw lastError;
}

/** Reads an optional positive integer from the Functions environment */
export function getAIIntegerSetting(name: string, defaultValue: number): number {
  const value = Number(process.env[name] ?? defaultValue);

  if (!Number.isSafeInteger(value) || value < 1) {
    throw new Error(`${name} must be a positive integer`);
  }

  return value;
}
