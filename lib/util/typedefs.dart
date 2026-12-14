import 'dart:io';

import '../models/meal/food.dart';
import '../models/meal/meal.dart';
import '../models/meal/nutrition.dart';
import '../screens/account/account_controller.dart';

typedef MealSummary = ({String en, String hr, MealType? mealType});

enum MealErrorType {
  generation('GENERATION'),
  noFoodInImage('NO_FOOD_IN_IMAGE'),
  noFoodInText('NO_FOOD_IN_TEXT'),
  imageUpload('IMAGE_UPLOAD'),
  descriptionLimit('DESCRIPTION_LIMIT'),
  missingInput('MISSING_INPUT'),
  rateLimit('RATE_LIMIT'),
  unknown(null);

  final String? code;

  const MealErrorType(this.code);

  /// Resolves stored codes and falls back for older records and unrecognized codes
  static MealErrorType fromCode(String? code) => values.firstWhere(
    (type) => type.code == code,
    orElse: () => unknown,
  );
}

typedef MealError = ({String? code, String en, String hr});

extension MealErrorTypeExtension on MealError {
  /// Exposes the stored error as a type while preserving the original code
  MealErrorType get type => MealErrorType.fromCode(code);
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
