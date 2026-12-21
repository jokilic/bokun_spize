import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../models/meal/food.dart';
import '../models/meal/meal.dart';
import '../models/meal/meal_metadata.dart';
import '../models/meal/nutrition.dart';
import '../models/notification/support_reply.dart';
import '../screens/account/account_controller.dart';
import '../screens/account/sheets/paywall/paywall_controller.dart';
import '../services/subscriptions_service.dart';

// TODO: Add descriptive comments under every typedef

typedef SupportReplyDraft = ({String messageId, String text});

typedef MealSummary = ({String en, String hr, MealType? mealType});

enum MealErrorType {
  generation('GENERATION'),
  noFoodInImage('NO_FOOD_IN_IMAGE'),
  noFoodInText('NO_FOOD_IN_TEXT'),
  imageUpload('IMAGE_UPLOAD'),
  descriptionLimit('DESCRIPTION_LIMIT'),
  missingInput('MISSING_INPUT'),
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

typedef AIMealResult = ({String? words, DateTime? dateTime, File? imageFile});

typedef AIMealAllowance = ({bool weeklyLimitEnabled, int? remainingFreeAICalls});

typedef MealImageUploadResult = ({String imageStoragePath, String? imageBlurHash});

typedef ManualMealResult = ({String name, DateTime? dateTime, Nutrition? nutrition, List<Food>? foods, File? imageFile, String? imageStoragePath});

typedef ReauthenticationResult = ({bool success, String? appleAuthorizationCode});

typedef ConfirmAccountDeletion = Future<bool> Function(String? password, Future<bool> Function() closeSheet);

typedef CalendarDays = ({int weightsCalendarDays, int walksCalendarDays});

typedef MealOpenedNumbers = ({int aiAddMealOpenedNumber, int manualAddMealOpenedNumber});

typedef SettingsValues = ({ThemeEnum theme});

typedef DailyMacroValues = ({
  double calories,
  double protein,
  double carbs,
  double fat,
});

/// Display data and tap action for a notification tile
typedef NotificationEntry = ({
  ValueKey<String> key,
  String title,
  String body,
  int? bodyMaxLines,
  DateTime date,
  DateTime sentAt,
  IconData icon,
  Color color,
  Future<void> Function() onPressed,
});

/// Describes the days contributing to the baseline for the latest value
typedef DailyComparison = ({
  double change,
  int recordedDays,
  int calendarDays,
  DateTime oldestDate,
});

typedef BlurHashColor = ({double red, double green, double blue});

/// Metadata returned by the callable after a successful AI meal save
typedef AIMealGenerationMetrics = ({
  String model,
  int durationMs,
  int backendDurationMs,
  int foodCount,
});

typedef SubscriptionsState = ({SubscriptionStatus status, AIMealAllowance? aiMealAllowance});

typedef PaywallState = ({
  PaywallPlansStatus plansStatus,
  List<Package> packages,
  String? selectedPackageId,
  bool isBilling,
  String? feedbackKey,
});

typedef AnnouncementSubmission = ({
  String id,
  Map<String, AnnouncementTranslation> copy,
});

typedef AnnouncementsState = ({
  AnnouncementSubmission? submission,
  bool isPublishing,
  String? publishResultKey,
  bool isRetrying,
  String? retryResultKey,
});

typedef ContactReply = ({String text, SupportReplyPushStatus pushStatus});

typedef AnnouncementTranslation = ({String title, String body});

/// Records meal provenance with AI generation duration in milliseconds when available
typedef MealMetadata = ({
  MealCreationMethod methodOfCreation,
  int? durationMilliseconds,
  String? model,
  DateTime? lastEditedAt,
});
