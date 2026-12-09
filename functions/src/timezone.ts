import {IANAZone} from "luxon";

/** App fallback and common timezone for AI quota resets */
export const DEFAULT_TIMEZONE = "Europe/Zagreb";

/** Resolves a stored timezone or falls back to Zagreb */
export function getValidTimezone(timezone: unknown): string {
  return typeof timezone === "string" && IANAZone.isValidZone(timezone) ? timezone : DEFAULT_TIMEZONE;
}
