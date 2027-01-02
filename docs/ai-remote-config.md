# AI settings

## Shared weekly allowance

Publish `ai_meal_free_weekly_limit` once as a **Number** in the Firebase Remote Config **Client** template. Use an unconditional whole number from 1 to 10,000. The app and Cloud Functions default to five when the parameter is missing.

The app reads the activated value and listens for changes. Cloud Functions read the global default directly with the Admin SDK. Keep this parameter out of conditional targeting, personalization and experiments because the server enforces the same allowance for every free account.

Firestore tracks usage and pending requests. Only successful meals consume the weekly allowance. The week resets Monday at midnight in Europe/Zagreb.

## Invalid submissions

The backend creates `users/{uid}/weeklyAIMealTriggers/invalid` on the first `NO_FOOD_IN_IMAGE` or `NO_FOOD_IN_TEXT` result. Each rejection adds the same server claim timestamp to `failed.done` and `invalid.done` in one transaction. Only `failed` contributes these attempts to rate limits. Each invalid write removes timestamps outside the configured rolling window and leaves successful submissions out of this history. Clients cannot read or write this document.

By default, the fourth invalid submission within 15 minutes sets `cooldownUntil` to 30 minutes after the server records the rejection. Until then, both free and Plus requests receive `INVALID_INPUT_COOLDOWN` with the original retry time. Blocked requests consume no attempts. In-flight results and configuration changes leave an active deadline unchanged. Increasing the window cannot recover previously discarded timestamps. The deadline applies across day and week boundaries and expires without a scheduled cleanup.

## Server settings

Publish these global parameters in the **Server** template. Numeric values must be whole numbers.

| Parameter | Type | Behavior |
| --- | --- | --- |
| `ai_meal_minute_limit` | Number | Attempts in a rolling 60 seconds, 1–10,000 |
| `ai_meal_free_daily_limit` | Number | Free attempts per Zagreb calendar day, 1–10,000 (default 10) |
| `ai_meal_plus_daily_limit` | Number | Plus attempts per Zagreb calendar day, 1–10,000 (default 50) |
| `ai_meal_invalid_limit` | Number | Invalid submissions allowed before the next one triggers a cooldown, 1–10,000 (default 3) |
| `ai_meal_invalid_window_minutes` | Number | Rolling window in minutes, 1–10,000 (default 15) |
| `ai_meal_invalid_cooldown_minutes` | Number | Duration of new cooldowns in minutes, 1–10,000 (default 30) |
| `ai_meal_max_description_length` | Number | Trimmed description length, 1–50,000 UTF-16 code units |
| `ai_meal_max_output_tokens` | Number | Output token budget per meal model attempt, 1–65,536 |
| `ai_daily_summary_max_output_tokens` | Number | Output token budget per daily summary model attempt, 1–65,536 |
| `isUsingLiteModel` | Boolean | Defaults to `false` for `gemini-3.8-flash`. Set to `true` for `gemini-3.5-flash-lite` |

Daily limits count successful, failed and pending attempts. Both tiers reset at midnight in Europe/Zagreb. The Plus limit must be at least the free limit. The backend verifies subscription access when a free daily or weekly limit affects the request.

The [selected model](../functions/src/ai-config.ts) handles meals and daily summaries for all accounts. HTTP 408, 429, 500, 502, 503 and 504 trigger one retry after one second on the same model. Food rejections, invalid responses and other errors end the request immediately.

The client flags for the AI meal button and daily summary controls only change visibility.

## Activation

Grant the functions' runtime identities read access to Remote Config. Each warm instance refreshes the templates it needs on demand after 60 seconds. Concurrent requests share a fetch. A failed fetch keeps the last valid value in memory or uses [local defaults](../functions/src/ai-remote-config.ts) on a cold start.

The app and backend refresh independently, so the badge can briefly differ from enforcement after publication. Each generation request uses one snapshot for validation, reservation, subscription rechecks, model retries and cooldown calculation.
