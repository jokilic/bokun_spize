/**
 * Synchronizes client-owned preferences with server-owned due timestamps
 *
 * The Flutter client can enable notifications and update its timezone but only
 * trusted server code decides when the next occurrence should be dispatched
 */

import {
  DocumentData,
  DocumentReference,
  FieldValue,
  Timestamp,
} from "firebase-admin/firestore";

import {
  getNotificationDefinitionForSettings,
  isNotificationDefinitionEnabled,
  NOTIFICATION_DEFINITIONS,
  NOTIFICATION_TYPES,
  NotificationDefinition,
  NotificationType,
} from "./notification-config";
import {getDate, getNextOccurrence} from "./scheduling";
import {getValidTimezone} from "./timezone";

/**
 * Pure schedule update where a Date writes a timestamp and null deletes a field
 */
export type SchedulePatch = Record<string, Date | null>;

/** Builds schedule changes after a client preference or timezone update */
export function buildSchedulePatch(
  before: DocumentData | undefined,
  after: DocumentData,
  now: Date,
  definitions: Record<NotificationType, NotificationDefinition> = NOTIFICATION_DEFINITIONS,
  forcedTypes: NotificationType[] = [],
): SchedulePatch {
  const patch: SchedulePatch = {};

  // Every enabled schedule must be recalculated when its local timezone changes
  const timezoneChanged = before?.timezone !== after.timezone;
  const beforeWeighReminderTime = getDate(before?.weighReminderTime);
  const afterWeighReminderTime = getDate(after.weighReminderTime);
  const weighReminderTimeChanged = beforeWeighReminderTime?.getTime() !== afterWeighReminderTime?.getTime();
  const beforeDailySummaryTime = getDate(before?.dailySummaryTime);
  const afterDailySummaryTime = getDate(after.dailySummaryTime);
  const dailySummaryTimeChanged = beforeDailySummaryTime?.getTime() !== afterDailySummaryTime?.getTime();

  for (const type of NOTIFICATION_TYPES) {
    const definition = getNotificationDefinitionForSettings(
      definitions[type],
      after,
    );
    const wasEnabled = before === undefined
      ? false
      : isNotificationDefinitionEnabled(before, definition);
    const isEnabled = isNotificationDefinitionEnabled(after, definition);
    const hasNextOccurrence = getDate(after[definition.nextAtField]) !== null;

    // Disabled notifications must not remain visible to indexed due queries
    if (!isEnabled && hasNextOccurrence) {
      patch[definition.nextAtField] = null;
      continue;
    }

    // Preserve an existing timestamp unless activation, repair or timezone change requires a new one
    const scheduleTimeChanged = type === "weightReminder"
      ? weighReminderTimeChanged
      : dailySummaryTimeChanged;

    if (isEnabled && (!wasEnabled || !hasNextOccurrence || timezoneChanged || scheduleTimeChanged || forcedTypes.includes(type))) {
      patch[definition.nextAtField] = getNextOccurrence(
        now,
        getValidTimezone(after.timezone),
        definition,
      );
    }
  }

  return patch;
}

/** Writes server-managed scheduling fields without changing client preferences */
export async function synchronizeNotificationSchedule(
  before: DocumentData | undefined,
  after: DocumentData,
  settingsReference: DocumentReference,
  now: Date,
  definitions: Record<NotificationType, NotificationDefinition> = NOTIFICATION_DEFINITIONS,
  forcedTypes: NotificationType[] = [],
): Promise<void> {
  // Keep calculation separate from persistence so scheduling rules remain easy to test
  const schedulePatch = buildSchedulePatch(
    before,
    after,
    now,
    definitions,
    forcedTypes,
  );
  const entries = Object.entries(schedulePatch);

  // Avoid writing the document again when client changes do not affect scheduling
  if (entries.length === 0) {
    return;
  }

  // A delayed event must never restore old preferences or overwrite an advanced occurrence
  await settingsReference.firestore.runTransaction(async (transaction) => {
    const current = (await transaction.get(settingsReference)).data();
    if (current === undefined || current.timezone !== after.timezone) {
      return;
    }

    for (const type of NOTIFICATION_TYPES) {
      const {enabledField, nextAtField} = definitions[type];
      const timeField = type === "weightReminder" ? "weighReminderTime" : "dailySummaryTime";
      const value = schedulePatch[nextAtField];
      if (value === undefined || current[enabledField] !== after[enabledField] ||
        getDate(current[timeField])?.getTime() !== getDate(after[timeField])?.getTime() ||
        getDate(current[nextAtField])?.getTime() !== getDate(after[nextAtField])?.getTime()) {
        continue;
      }

      transaction.update(settingsReference, {
        [nextAtField]: value === null ? FieldValue.delete() : Timestamp.fromDate(value),
      });
    }
  });
}
