# AI settings

Change these global parameters in the Firebase Remote Config **Server** template. The defaults live in [ai-remote-config.ts](../functions/src/ai-remote-config.ts). Removing a parameter restores its default on the next successful sync.

| Parameter | Type | Behavior |
| --- | --- | --- |
| `ai_meal_free_weekly_limit` | Number | Successful free meals per Zagreb week, 1–10,000 |
| `ai_meal_minute_limit` | Number | Attempts in a rolling 60 seconds, 1–10,000 |
| `ai_meal_daily_limit` | Number | Attempts per Zagreb calendar day, 1–10,000 |
| `ai_meal_max_description_length` | Number | Trimmed description length, 1–50,000 UTF-16 code units |
| `ai_meal_max_output_tokens` | Number | Output token budget per meal model attempt, 1–65,536 |
| `ai_daily_summary_max_output_tokens` | Number | Output token budget per daily summary model attempt, 1–65,536 |
| `ai_model` | String | Preferred model for meals and daily summaries, selected from [AI_MODEL_NAMES](../functions/src/ai-config.ts) |

Use whole numbers and unconditional values. The model runs first, followed by the remaining supported models in their existing order. The client flags for the AI meal button and daily summary controls only change visibility.

## Activation

The scheduled function `syncAIRemoteConfig` evaluates the server template every five minutes. It updates only changed documents in one Firestore transaction. A failed fetch or invalid parameter preserves the last valid settings and reports a function error. If a document has never been initialized, the function seeds it with server defaults.

- `appConfig/aiMealAllowance` contains only the weekly limit. Signed-in clients can read it. Access checks and meal reservations use the same value.
- `serverConfig/ai` holds the remaining parameters and is inaccessible to clients.

The app watches the allowance and the account's successful attempts. Missing allowance data leaves free access unknown. Changing the limit keeps existing usage and reservations. The week resets Monday at midnight in Europe/Zagreb.

## Rollout

1. Publish the desired global values in the Server template. Ensure the sync function's runtime identity can read Remote Config and write the two Firestore documents.
2. Deploy Firestore rules and Cloud Functions, including the sync job, both AI callables and the scheduled notification dispatcher.
3. Run the sync job or wait for its first successful run. Verify both documents and the weekly limit before releasing the updated app.
4. Keep older builds in mind. They still use the client template or their bundled allowance until updated. Retire the client weekly parameter once those versions are no longer supported.

For subsequent changes, publish the server template and check the next sync. To roll back, restore the previous server template and resync.
