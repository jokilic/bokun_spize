/** Reads the configured text for a backend error returned to the app */
export function getBackendErrorMessage(name: `ERROR_${string}`): string {
  const message = process.env[name];
  if (message === undefined || message.trim().length === 0) {
    throw new Error(`Missing backend error message: ${name}`);
  }
  return message;
}

export type AIMealErrorCode =
  | "GENERATION"
  | "NO_FOOD_IN_IMAGE"
  | "NO_FOOD_IN_TEXT"
  | "IMAGE_UPLOAD"
  | "DESCRIPTION_LIMIT"
  | "MISSING_INPUT"
  | "RATE_LIMIT";

export interface LocalizedAIMealError {
  code: AIMealErrorCode;
  en: string;
  hr: string;
}

/** Returns the stored error code with both translations */
export function getLocalizedAIMealErrorMessage(name: AIMealErrorCode): LocalizedAIMealError {
  return {
    code: name,
    en: getBackendErrorMessage(`ERROR_AI_MEAL_${name}_EN`),
    hr: getBackendErrorMessage(`ERROR_AI_MEAL_${name}_HR`),
  };
}
