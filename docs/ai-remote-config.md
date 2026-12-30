# AI settings

## Shared weekly allowance

Publish `ai_meal_free_weekly_limit` once as a **Number** in the Firebase Remote Config **Client** template. Use an unconditional whole number from 1 to 10,000. The app and Cloud Functions default to five when the parameter is missing.

The app reads the activated value and listens for changes. Cloud Functions read the global default directly with the Admin SDK. Keep this parameter out of conditional targeting, personalization and experiments because the server enforces the same allowance for every free account.

Firestore tracks usage and pending requests. Only successful meals consume the weekly allowance. The week resets Monday at midnight in Europe/Zagreb.

## Server settings

Publish these global parameters in the **Server** template. Numeric values must be whole numbers.

| Parameter | Type | Behavior |
| --- | --- | --- |
| `ai_meal_minute_limit` | Number | Attempts in a rolling 60 seconds, 1–10,000 |
| `ai_meal_daily_limit` | Number | Attempts per Zagreb calendar day, 1–10,000 |
| `ai_meal_max_description_length` | Number | Trimmed description length, 1–50,000 UTF-16 code units |
| `ai_meal_max_output_tokens` | Number | Output token budget per meal model attempt, 1–65,536 |
| `ai_daily_summary_max_output_tokens` | Number | Output token budget per daily summary model attempt, 1–65,536 |
| `ai_model` | String | Preferred model for meals and daily summaries, selected from [AI_MODEL_NAMES](../functions/src/ai-config.ts) |

The preferred model runs first, followed by the remaining supported models in their existing order. The client flags for the AI meal button and daily summary controls only change visibility.

## Activation

Grant the functions' runtime identities read access to Remote Config. Each warm instance refreshes the templates it needs on demand after 60 seconds. Concurrent requests share a fetch. A failed fetch keeps the last valid value in memory or uses [local defaults](../functions/src/ai-remote-config.ts) on a cold start.

The app and backend refresh independently, so the badge can briefly differ from enforcement after publication. Each generation request uses one snapshot for validation, reservation, subscription rechecks and model retries.
