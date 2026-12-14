/** Reads the configured text for a backend error returned to the app */
export function getBackendErrorMessage(name: `ERROR_${string}`): string {
  const message = process.env[name];
  if (message === undefined || message.trim().length === 0) {
    throw new Error(`Missing backend error message: ${name}`);
  }
  return message;
}
