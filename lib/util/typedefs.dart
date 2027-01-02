import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/localized_value.dart';
import '../models/meal/food.dart';
import '../models/meal/meal.dart';
import '../models/meal/meal_metadata.dart';
import '../models/meal/nutrition.dart';
import '../models/notification/support_reply.dart';
import '../models/plus_offer.dart';
import '../models/plus_subscription.dart';
import '../screens/account/account_controller.dart';
import '../screens/account/sheets/paywall/paywall_controller.dart';
import '../services/subscriptions_service.dart';

/// Pairs an unsent reply with the support message it answers
typedef SupportReplyDraft = ({
  String messageId,
  String text,
});

/// Provides English and Croatian meal summaries and the meal type when known
typedef MealSummary = ({
  String en,
  String hr,
  MealType? mealType,
});

enum MealErrorType {
  generation('GENERATION'),
  noFoodInImage('NO_FOOD_IN_IMAGE'),
  noFoodInText('NO_FOOD_IN_TEXT'),
  imageUpload('IMAGE_UPLOAD'),
  descriptionLimit('DESCRIPTION_LIMIT'),
  missingInput('MISSING_INPUT'),
  invalidInputCooldown('INVALID_INPUT_COOLDOWN'),
  rateLimit('RATE_LIMIT');

  final String code;

  const MealErrorType(this.code);

  /// Resolves a stored code to a supported meal error type
  static MealErrorType? fromCode(String code) {
    for (final type in values) {
      if (type.code == code) {
        return type;
      }
    }

    return null;
  }
}

/// Collects the optional description, meal time and photo for AI analysis
typedef AIMealResult = ({
  String? words,
  DateTime? dateTime,
  File? imageFile,
});

/// Identifies the uploaded meal image and its optional BlurHash preview
typedef MealImageUploadResult = ({
  String imageStoragePath,
  String? imageBlurHash,
});

/// Captures a manually entered meal with optional time, nutrition, foods and image details
typedef ManualMealResult = ({
  String name,
  DateTime? dateTime,
  Nutrition? nutrition,
  List<Food>? foods,
  File? imageFile,
  String? imageStoragePath,
});

/// Reports whether reauthentication succeeded and includes an Apple authorization code when available
typedef ReauthenticationResult = ({
  bool success,
  String? appleAuthorizationCode,
});

/// Handles deletion confirmation with an optional password and a callback to close the sheet
typedef ConfirmAccountDeletion = Future<bool> Function(
  String? password,
  Future<bool> Function() closeSheet,
);

/// Keeps separate calendar day counts for weight and walk tracking
typedef CalendarDays = ({
  int weightsCalendarDays,
  int walksCalendarDays,
});

/// Counts how often the AI and manual meal entry screens have each been opened
typedef MealOpenedNumbers = ({
  int aiAddMealOpenedNumber,
  int manualAddMealOpenedNumber,
});

/// Stores the selected app theme
typedef SettingsValues = ({
  ThemeEnum theme,
});

/// Groups calories, protein, carbohydrates and fat for a single day
typedef DailyMacroValues = ({
  double calories,
  double protein,
  double carbs,
  double fat,
});

/// Defines the content, timestamp, appearance and tap action for a notification tile
typedef NotificationEntry = ({
  ValueKey<String> key,
  String title,
  String body,
  int? bodyMaxLines,
  DateTime sentAt,
  IconData icon,
  Color color,
  Future<void> Function() onPressed,
});

/// Describes the change from the baseline, its oldest date and the counts of recorded and calendar days
typedef DailyComparison = ({
  double change,
  int recordedDays,
  int calendarDays,
  DateTime oldestDate,
});

/// Represents a BlurHash color as red, green and blue components
typedef BlurHashColor = ({
  double red,
  double green,
  double blue,
});

/// Reports the model, food count and total and backend durations in milliseconds after a successful AI meal save
typedef AIMealGenerationMetrics = ({
  String model,
  int durationMs,
  int backendDurationMs,
  int foodCount,
});

/// Shares subscription access, the current free account offer and the AI meal allowance
typedef SubscriptionsState = ({
  SubscriptionStatus status,
  PlusSubscription? plus,
  PlusOffer? offer,
  int? remainingFreeAICalls,
});

/// Returns activation status and one-time feedback for a billing action
typedef PaywallBillingResult = ({
  bool isActive,
  PaywallFeedback? feedback,
});

/// Tracks paywall loading status and billing activity
typedef PaywallState = ({
  PaywallPackageStatus packageStatus,
  bool isBillingInProgress,
});

/// Groups an announcement ID with its translations keyed by language
typedef AnnouncementSubmission = ({
  String id,
  LocalizedValue<AnnouncementTranslation> announcement,
});

/// Pairs the reply text with the status of its push notification
typedef ContactReply = ({
  String text,
  SupportReplyPushStatus pushStatus,
});

/// Contains the announcement title and body for one language
typedef AnnouncementTranslation = ({
  String title,
  String body,
});

/// Records how the meal was created and, when available, the AI model, generation time in milliseconds and last edit time
typedef MealMetadata = ({
  MealCreationMethod methodOfCreation,
  int? durationMilliseconds,
  String? model,
  DateTime? lastEditedAt,
});

/// Immutable settings shared by widgets and services
typedef RemoteConfigState = ({
  int aiMealFreeWeeklyLimit,
  int maxFreeCalendarDays,
  bool showImageMealListTile,
  int mealImageWebpQuality,
  int minimumSearchLength,
  Duration searchDelay,
  int latestEntriesLimit,
  Duration stepsRefreshInterval,
  Duration speechListenFor,
  Duration speechPauseFor,
  Duration speechPhrasePause,
  Duration firebaseTimeout,
  bool aiMealsEnabled,
  bool aiDailySummaryEnabled,
});
