/** Reads the configured text for a backend error returned to the app */
export function getBackendErrorMessage(name: `ERROR_${string}`): string {
  const message = process.env[name];
  if (message === undefined || message.trim().length === 0) {
    throw new Error(`Missing backend error message: ${name}`);
  }
  return message;
}

/** Reads both translations of an AI meal error for storage */
export function getLocalizedAIMealErrorMessage(name: string): { en: string; hr: string } {
  return {
    en: getBackendErrorMessage(`ERROR_AI_MEAL_${name}_EN`),
    hr: getBackendErrorMessage(`ERROR_AI_MEAL_${name}_HR`),
  };
}
