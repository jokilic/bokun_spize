/** Reads the configured text for a backend error returned to the app */
export function getBackendErrorMessage(name: `ERROR_${string}`): string {
  const message = process.env[name];
  if (message === undefined || message.trim().length === 0) {
    throw new Error(`Missing backend error message: ${name}`);
  }
  return message;
}

/** Reads AI meal error copy in the request language */
export function getLocalizedAIMealErrorMessage(name: string, languageCode: string): string {
  const locale = languageCode === "en" ? "EN" : "HR";
  return getBackendErrorMessage(`ERROR_AI_MEAL_${name}_${locale}`);
}
