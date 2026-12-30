/// Corner radius in logical pixels for list tiles, sheets, and other rounded widgets
const listTileRadius = 32.0;

/// Default spacing in logical pixels on each side of screen and sheet content
const marginHorizontal = 20.0;

/// Width and height in logical pixels of a standard list tile icon container
const listTileIconRadius = 56.0;

/// Width and height in logical pixels of a compact list tile icon container
const listTileIconSmallRadius = 34.0;

/// Gaussian blur strength behind modals, with higher values producing more blur
const modalBackdropBlurSigma = 8.0;

/// Base height in logical pixels of the nutrition bars in meal views
const nutritionValuesHeight = 7.0;

/// WebP compression quality for uploaded meal photos
const mealImageWebpQuality = 50;

/// Whether to show available meal photos in the meal list and search results
const showImageMealListTile = false;

/// Free AI meals per week shown in the app, kept in sync with `AI_MEAL_FREE_WEEKLY_LIMIT` on the server
const aiMealFreeWeeklyLimit = 5;

/// Minimum number of characters required to start a meal search
const minimumSearchLength = 3;

/// Maximum number of recent entries fetched per Firestore query for contact
/// messages, announcements, daily summaries, and support replies
/// Also caps the combined notification history shown to the user
const latestEntriesLimit = 100;

/// Links for subscriptions
const appleSubscriptionsUrl = 'https://apps.apple.com/account/subscriptions';
const googleSubscriptionsUrl = 'https://play.google.com/store/account/subscriptions';

/// `RevenueCat` SDK keys for `Android`, `iOS` & `test` builds
const iosApiKey = 'appl_ZuELwNboOrsjjdpHNTBGgLATZcC';
const androidApiKey = 'goog_uPhPsNqlipNOIIaKPMAJBHJUrST';
const testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';
