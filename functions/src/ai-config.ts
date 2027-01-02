import { ApiError, ThinkingLevel } from "@google/genai";
import { setTimeout as delay } from "node:timers/promises";

/** Thinking level for all generation requests */
export const AI_THINKING_LEVEL = ThinkingLevel.LOW;

/** Default model for meals and daily summaries */
export const AI_FULL_MODEL = "gemini-3.8-flash";

/** Lightweight model selected by Remote Config */
export const AI_LITE_MODEL = "gemini-3.5-flash-lite";

export type AIModelName = typeof AI_FULL_MODEL | typeof AI_LITE_MODEL;

/** Resolve the model once per generation request */
export function getActiveAIModel(isUsingLiteModel: boolean): AIModelName {
  return isUsingLiteModel ? AI_LITE_MODEL : AI_FULL_MODEL;
}

/** Retry a temporary API failure once on the same model */
export async function generateWithAIRetry<Result>(
  model: AIModelName,
  attempt: (model: AIModelName) => Promise<Result>,
  onFailure?: (model: AIModelName, error: unknown) => void,
): Promise<Result> {
  for (let attemptIndex = 0; ; attemptIndex++) {
    try {
      return await attempt(model);
    } catch (error) {
      onFailure?.(model, error);
      if (attemptIndex > 0 || !(error instanceof ApiError) || ![408, 429, 500, 502, 503, 504].includes(error.status)) {
        throw error;
      }
      await delay(1000);
    }
  }
}
