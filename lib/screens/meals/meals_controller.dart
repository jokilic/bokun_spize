import 'dart:async';
import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:uuid/uuid.dart';

import '../../models/meal/ai_meal_quota_error.dart';
import '../../models/meal/meal.dart';
import '../../models/meal/meal_metadata.dart';
import '../../services/firebase_service.dart';
import '../../services/storage_service.dart';
import '../../theme/extensions.dart';
import '../../util/crashlytics.dart';
import '../../util/date_time.dart';
import '../../util/null_state.dart';
import '../../util/parse.dart';
import '../../util/snackbars.dart';
import '../../util/tracking.dart';
import '../../util/typedefs.dart';
import '../../widgets/blurred_modal_bottom_sheet.dart';
import '../../widgets/calendar_sheet.dart';
import '../ai_add_meal/ai_add_meal_screen.dart';
import '../manual_add_meal/manual_add_meal_screen.dart';

class MealsController extends ValueNotifier<({DateTime requestedDate, DateTime? currentlyVisibleDate, List<Meal> meals, bool isLoading, String? error})> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;
  final StorageService storage;
  String languageCode;

  MealsController({
    required this.firebase,
    required this.storage,
    required this.languageCode,
  }) : super((
         requestedDate: DateUtils.dateOnly(
           DateTime.now(),
         ),
         currentlyVisibleDate: null,
         meals: const [],
         isLoading: false,
         error: null,
       ));

  ///
  /// INIT
  ///

  void init() => listenToMeals(
    date: value.requestedDate,
  );

  ///
  /// DISPOSE
  ///

  @override
  Future<void> onDispose() async {
    await mealsSubscription?.cancel();
    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  StreamSubscription<List<Meal>>? mealsSubscription;

  ///
  /// METHODS
  ///

  /// Updates the active `date` and switches the meal listener to that day
  void updateDate(DateTime newValue) {
    final selectedDate = DateUtils.dateOnly(newValue);

    if (DateUtils.isSameDay(value.requestedDate, selectedDate)) {
      return;
    }

    listenToMeals(
      date: selectedDate,
    );
  }

  /// Keeps the displayed day visible until meals from [date] arrive
  void listenToMeals({required DateTime date}) {
    mealsSubscription?.cancel();

    mealsSubscription = firebase
        .listenToMeals(
          date: date,
          languageCode: languageCode,
        )
        .listen(
          (meals) {
            updateState(
              currentlyVisibleDate: date,
              meals: meals,
              isLoading: false,
              error: null,
            );
          },
          onError: (error) {
            log(
              'Listening to meals failed',
              error: error,
            );

            updateState(
              currentlyVisibleDate: null,
              meals: const [],
              isLoading: false,
              error: 'mealsCouldNotBeLoaded'.tr(),
            );
          },
        );

    updateState(
      requestedDate: date,
      isLoading: true,
      error: null,
    );
  }

  /// Restarts the listener after an error
  void retryMeals() => listenToMeals(
    date: value.requestedDate,
  );

  /// Restarts meal parsing when the active app language changes
  void updateLanguageCode(String newLanguageCode) {
    if (languageCode == newLanguageCode) {
      return;
    }

    languageCode = newLanguageCode;
    listenToMeals(
      date: value.requestedDate,
    );
  }

  /// Deletes `meal` from [Firebase]
  Future<bool> deleteMeal({
    required Meal meal,
    required BuildContext context,
  }) async {
    final success = await firebase.deleteMeal(
      meal: meal,
    );

    /// Delete failed, show error snackbar
    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: 'mealDeleteFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }

    return success;
  }

  /// Opens [CalendarSheet] and updates the selected `date`
  Future<void> updateDateViaPicker(BuildContext context) async {
    track(
      AnalyticsEvent.mealCalendarUsed,
    );

    return showBlurredModalBottomSheet(
      sheet: SheetName.calendar,
      context: context,
      builder: (context) => CalendarSheet(
        showConfirmButton: false,
        subtitle: 'mealsCalendarSubtitle'.tr(),
        primaryColor: context.colors.protein,
        dateValue: value.requestedDate,
        onDateChanged: updateDate,
      ),
    );
  }

  /// Opens the AI meal form and submits the draft returned by the form
  Future<void> onAddAIMealPressed(
    BuildContext context, {
    required String languageCode,
  }) async {
    final uid = firebase.auth.currentUser?.uid;
    if (uid == null || !context.mounted) {
      return;
    }

    /// Generate `newMealId`
    final newMealId = const Uuid().v1();
    final aiAddMealOpenedNumber = storage.incrementAIAddMealOpenedNumber();

    track(
      AnalyticsEvent.addMealOpened,
      parameters: {
        'method': MealAnalyticsMethod.ai.name,
      },
    );

    /// Show [AIAddMealScreen] for adding `AI meal`
    final result = await showBlurredModalBottomSheet<AIMealResult>(
      sheet: SheetName.aiAddMeal,
      context: context,
      builder: (context) => AIAddMealScreen(
        mealId: newMealId,
        shouldShowExplanation: aiAddMealOpenedNumber <= 5,
      ),
    );

    /// Sheet was dismissed, do nothing
    if (result == null) {
      track(
        AnalyticsEvent.mealCreationAbandoned,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
        },
      );
      return;
    }
    if (!context.mounted || uid != firebase.auth.currentUser?.uid) {
      return;
    }

    track(
      AnalyticsEvent.mealSubmitted,
      parameters: {
        'method': MealAnalyticsMethod.ai.name,
      },
    );

    /// Submit meal returned from [AIAddMealScreen]
    await submitAIMeal(
      context,
      result: result,
      mealId: newMealId,
      languageCode: languageCode,
      uid: uid,
    );
  }

  /// Submits the `AI meal` and shows an error snackbar if submission fails
  Future<void> submitAIMeal(
    BuildContext context, {
    required AIMealResult result,
    required String mealId,
    required String languageCode,
    required String uid,
  }) async {
    try {
      final success = await createAIMeal(
        result: result,
        newMealId: mealId,
        languageCode: languageCode,
      );

      /// Meal creation failed, show error snackbar
      if (!success && context.mounted) {
        showSnackbar(
          context,
          text: 'mealAddFailure'.tr(),
          icon: PhosphorIconsBold.warningOctagon,
        );
      }
    } on AIMealAccessError catch (error) {
      final unavailable = error == AIMealAccessError.unavailable;
      track(
        unavailable ? AnalyticsEvent.subscriptionCheckUnavailable : AnalyticsEvent.aiAccessDenied,
        parameters: {
          'source': 'submission',
        },
      );
      track(
        AnalyticsEvent.mealSaveFailed,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'reason': (unavailable ? MealSaveFailure.request : MealSaveFailure.quota).eventValue,
        },
      );

      /// Skip access feedback if the screen closed or the signed-in user changed
      if (!context.mounted || uid != firebase.auth.currentUser?.uid) {
        return;
      }

      /// Show whether the subscription check failed or the weekly allowance was used up
      showSnackbar(
        context,
        text: error == AIMealAccessError.unavailable
            ? 'subscriptionCheckUnavailable'.tr()
            : 'aiMealWeeklyLimitReached'.tr(
                args: ['appName'.tr()],
              ),
        icon: PhosphorIconsBold.warningOctagon,
      );
    } on AIMealQuotaError catch (error) {
      /// Log the quota failure even if the screen has closed
      track(
        AnalyticsEvent.mealSaveFailed,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'reason': MealSaveFailure.quota.eventValue,
        },
      );

      if (!context.mounted || uid != firebase.auth.currentUser?.uid) {
        return;
      }

      /// Explain the cooldown using the remaining time from the server
      if (error.cooldownMinutes case final minutes?) {
        showSnackbar(
          context,
          text: 'aiMealInvalidCooldown'.plural(minutes),
          icon: PhosphorIconsBold.clockCountdown,
        );

        return;
      }

      /// Format the retry time in the app language for the quota snackbar
      final retryAt = getDateString(
        date: error.retryAt.toLocal(),
        dateFormat: 'dd MMM, HH:mm',
        languageCode: context.locale.languageCode,
        useTodayYesterdayTomorrow: false,
      );

      showSnackbar(
        context,
        text: 'aiMealLimitReached'.tr(
          args: [retryAt],
        ),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Saves a loading meal and submits its inputs for backend AI generation
  Future<bool> createAIMeal({
    required AIMealResult result,
    required String newMealId,
    required String languageCode,
  }) async {
    final saveTimer = Stopwatch()..start();

    /// Trigger validation and return if fail
    if (!isValidAIMealResult(result)) {
      track(
        AnalyticsEvent.mealSaveFailed,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'reason': MealSaveFailure.validation.eventValue,
        },
      );

      return false;
    }

    final words = result.words?.trim();

    /// Create `loading meal`
    final loadingMeal = Meal(
      id: newMealId,
      mealDateTime: result.dateTime!,
      originalText: words == null || words.isEmpty ? null : words,
      metadata: createMealMetadata(MealCreationMethod.ai),
      isLoading: true,
    );

    try {
      /// Show the selected date before the latency-compensated Firestore write
      updateDate(
        loadingMeal.mealDateTime,
      );

      /// Create the list item before invoking backend generation
      final loadingMealWritten = await firebase.writeMeal(
        newMeal: loadingMeal,
      );

      if (!loadingMealWritten) {
        track(
          AnalyticsEvent.mealSaveFailed,
          parameters: {
            'method': MealAnalyticsMethod.ai.name,
            'reason': MealSaveFailure.persistence.eventValue,
          },
        );

        return false;
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'prepare_ai_meal_save',
      );
      log(
        'Adding AI meal failed',
        error: error,
      );
      track(
        AnalyticsEvent.mealSaveFailed,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'reason': MealSaveFailure.persistence.eventValue,
        },
      );

      return false;
    }

    /// The callable uploads the image and generates the meal concurrently
    final outcome = await firebase.generateAIMeal(
      mealId: loadingMeal.id,
      languageCode: languageCode,
      imageFile: result.imageFile,
    );
    saveTimer.stop();

    if (outcome.failure case final failure?) {
      track(
        AnalyticsEvent.mealSaveFailed,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'reason': failure.eventValue,
        },
      );
      return false;
    }

    if (outcome.pending) {
      /// The backend already owns this request, so do not count another saved meal
      track(
        AnalyticsEvent.mealSavePending,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
        },
      );
    } else {
      track(
        AnalyticsEvent.mealSaved,
        parameters: {
          'method': MealAnalyticsMethod.ai.name,
          'duration_ms': saveTimer.elapsedMilliseconds,
          'has_photo': result.imageFile != null ? 1 : 0,
          if (outcome.metrics case final generation?) ...{
            'ai_model': generation.model,
            'ai_generation_ms': generation.durationMs,
            'ai_backend_ms': generation.backendDurationMs,
            'food_count': generation.foodCount,
          },
        },
      );
    }

    return true;
  }

  /// Opens [ManualAddMealScreen] to add, copy, or edit a meal
  Future<void> onAddManualMealPressed(
    BuildContext context, {
    required Meal? passedMeal,
    required bool isCopyingMeal,
  }) async {
    final isEditingMeal = passedMeal != null && !isCopyingMeal;
    final isAddingMeal = passedMeal == null && !isCopyingMeal;
    final shouldShowExplanation = isAddingMeal && storage.incrementManualAddMealOpenedNumber() <= 5;

    /// Keep the existing `mealId` when editing
    final mealId = isEditingMeal ? passedMeal.id : const Uuid().v1();

    if (isAddingMeal) {
      track(
        AnalyticsEvent.addMealOpened,
        parameters: {
          'method': MealAnalyticsMethod.manual.name,
        },
      );
    }

    /// Show [ManualAddMealScreen]
    final result = await showBlurredModalBottomSheet<ManualMealResult>(
      sheet: SheetName.manualAddMeal,
      context: context,
      builder: (sheetContext) => ManualAddMealScreen(
        mealId: mealId,
        passedMeal: passedMeal,
        isCopyingMeal: isCopyingMeal,
        onDeletePressed: isEditingMeal
            ? () => deleteMeal(
                meal: passedMeal,
                context: context,
              )
            : null,
        shouldShowExplanation: shouldShowExplanation,
      ),
    );

    /// Sheet was dismissed, do nothing
    if (result == null) {
      if (isAddingMeal) {
        track(
          AnalyticsEvent.mealCreationAbandoned,
          parameters: {
            'method': MealAnalyticsMethod.manual.name,
          },
        );
      }
      return;
    }

    if (isAddingMeal) {
      track(
        AnalyticsEvent.mealSubmitted,
        parameters: {
          'method': MealAnalyticsMethod.manual.name,
        },
      );
    }

    final saveTimer = Stopwatch()..start();

    /// Save edits to the original `meal` or create a new entry
    final success = isEditingMeal
        ? await updateManualMeal(
            result: result,
            passedMeal: passedMeal,
          )
        : await createManualMeal(
            result: result,
            newMealId: mealId,
            passedMeal: passedMeal,
            isCopyingMeal: isCopyingMeal,
          );
    saveTimer.stop();

    if (success && isAddingMeal) {
      track(
        AnalyticsEvent.mealSaved,
        parameters: {
          'method': MealAnalyticsMethod.manual.name,
          'duration_ms': saveTimer.elapsedMilliseconds,
          'has_photo': result.imageFile != null || result.imageStoragePath != null ? 1 : 0,
        },
      );
    } else if (success && isCopyingMeal) {
      track(
        AnalyticsEvent.mealCopied,
      );
    }

    if (!success && isCopyingMeal) {
      track(
        AnalyticsEvent.mealCopyFailed,
      );
    }

    /// Saving failed, show error snackbar
    if (!success && context.mounted) {
      showSnackbar(
        context,
        text: isEditingMeal ? 'mealUpdateFailure'.tr() : 'mealAddFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }
  }

  /// Saves a copied meal or a loading manual meal followed by its completed data
  Future<bool> createManualMeal({
    required ManualMealResult result,
    required String newMealId,
    required Meal? passedMeal,
    required bool isCopyingMeal,
  }) async {
    final dateTime = result.dateTime;

    /// Tracks failures in the manual creation funnel
    void recordFailure(MealSaveFailure failure) {
      if (!isCopyingMeal) {
        track(
          AnalyticsEvent.mealSaveFailed,
          parameters: {
            'method': MealAnalyticsMethod.manual.name,
            'reason': failure.eventValue,
          },
        );
      }
    }

    /// Return if the meal date is missing
    if (dateTime == null) {
      recordFailure(
        MealSaveFailure.validation,
      );
      return false;
    }

    try {
      /// Meal is being copied
      if (isCopyingMeal && passedMeal != null) {
        /// Upload copied meal to [Firebase]
        final mealWritten = await firebase.writeMeal(
          newMeal: passedMeal.copyWith(
            id: newMealId,
            mealDateTime: dateTime,
            metadata: createMealMetadata(MealCreationMethod.copied),
          ),
          preserveLocalizedData: true,
        );

        if (mealWritten) {
          /// Show the date where the newly saved meal belongs
          updateDate(dateTime);
        }

        return mealWritten;
      }

      /// Save `loading meal` so it appears while the image uploads
      final loadingMeal = Meal(
        id: newMealId,
        mealDateTime: dateTime,
        metadata: createMealMetadata(MealCreationMethod.manual),
        isLoading: true,
      );

      /// Write `loading meal` to [Firebase]
      final loadingMealWritten = await firebase.writeMeal(
        newMeal: loadingMeal,
      );

      if (!loadingMealWritten) {
        recordFailure(
          MealSaveFailure.persistence,
        );
        return false;
      }

      /// Show the date where the new `meal` belongs
      updateDate(
        loadingMeal.mealDateTime,
      );

      /// Upload the image and prepare the completed manual `meal`
      final outcome = await processManualMeal(
        loadingMeal: loadingMeal,
        result: result,
      );

      /// Update completed `meal` to [Firebase]
      final mealUpdated = await firebase.updateMeal(
        newMeal: outcome.meal,
      );

      if (!mealUpdated) {
        recordFailure(
          MealSaveFailure.persistence,
        );
      } else if (!outcome.success) {
        recordFailure(
          MealSaveFailure.imageUpload,
        );
      }
      return mealUpdated && outcome.success;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'save_manual_meal',
      );
      recordFailure(
        MealSaveFailure.persistence,
      );
      log(
        'Adding manual meal failed',
        error: error,
      );
      return false;
    }
  }

  /// Saves edits to the existing `meal` and shows its selected date
  Future<bool> updateManualMeal({
    required ManualMealResult result,
    required Meal passedMeal,
  }) async {
    /// Count failed edits separately from cleanup after a committed edit
    bool failedEdit() {
      track(
        AnalyticsEvent.mealEditFailed,
      );
      return false;
    }

    final dateTime = result.dateTime;

    if (dateTime == null) {
      return failedEdit();
    }

    try {
      final hasOnlyDateTimeChanges =
          passedMeal.localizedData != null &&
          result.name == passedMeal.name &&
          result.nutrition == passedMeal.nutrition &&
          listEquals(
            result.foods ?? const [],
            passedMeal.foods ?? const [],
          ) &&
          result.imageFile == null &&
          result.imageStoragePath == passedMeal.imageStoragePath;

      /// Update the meal date and edit metadata while preserving localized text
      if (hasOnlyDateTimeChanges) {
        final mealUpdated = await firebase.updateMealDateTime(
          meal: passedMeal,
          mealDateTime: dateTime,
        );

        if (!mealUpdated) {
          return failedEdit();
        }
        track(
          AnalyticsEvent.mealEdited,
        );
        updateDate(dateTime);
        return true;
      }

      final outcome = await processManualMeal(
        loadingMeal: passedMeal,
        result: result,
      );

      /// Keep the original `meal` intact if the replacement image fails to upload
      if (!outcome.success) {
        return failedEdit();
      }

      final mealUpdated = await firebase.updateMeal(
        newMeal: outcome.meal,
        isEdit: true,
      );

      if (!mealUpdated) {
        return failedEdit();
      }
      track(
        AnalyticsEvent.mealEdited,
      );
      updateDate(
        outcome.meal.mealDateTime,
      );

      /// Clean up removed or replaced images only after the edited meal is saved
      final previousImageStoragePath = passedMeal.imageStoragePath;

      if (previousImageStoragePath != null && previousImageStoragePath != outcome.meal.imageStoragePath) {
        return await firebase.deleteMealImageIfUnused(
          imageStoragePath: previousImageStoragePath,
        );
      }
      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'save_manual_meal_edit',
      );
      log(
        'Updating manual meal failed',
        error: error,
      );
      return failedEdit();
    }
  }

  /// Upload image and return finished manual `meal` containing its data or errors
  Future<({Meal meal, bool success})> processManualMeal({
    required Meal loadingMeal,
    required ManualMealResult result,
  }) async {
    final imageFile = result.imageFile;
    final imageUploadResult = imageFile != null
        ? await firebase.uploadMealImage(
            imageFile: imageFile,
          )
        : null;
    final imageStoragePath = imageFile != null ? imageUploadResult?.imageStoragePath : result.imageStoragePath;
    final imageBlurHash = imageFile != null
        ? imageUploadResult?.imageBlurHash
        : imageStoragePath == loadingMeal.imageStoragePath
        ? loadingMeal.imageBlurHash
        : null;
    final imageUploadFailed = imageFile != null && imageUploadResult == null;

    /// Finish loading and preserve the meal data even if the image upload fails
    return (
      meal: Meal(
        id: loadingMeal.id,
        mealDateTime: result.dateTime ?? loadingMeal.mealDateTime,
        emoji: loadingMeal.emoji,
        color: loadingMeal.color,
        originalText: loadingMeal.originalText,
        metadata: loadingMeal.metadata,
        name: result.name,
        nutrition: result.nutrition,
        foods: result.foods,
        mealSummary: loadingMeal.getEditedMealSummary(
          editedNutrition: result.nutrition,
          editedFoods: result.foods,
        ),
        localizedData: loadingMeal.getEditedLocalizedData(editedName: result.name),
        imageStoragePath: imageStoragePath,
        imageBlurHash: imageBlurHash,
        isLoading: false,
        errors: imageUploadFailed ? [MealErrorType.imageUpload] : null,
      ),
      success: !imageUploadFailed,
    );
  }

  /// Updates `state`
  void updateState({
    DateTime? requestedDate,
    Object? currentlyVisibleDate = nullStateNoChange,
    List<Meal>? meals,
    bool? isLoading,
    Object? error = nullStateNoChange,
  }) => value = (
    requestedDate: requestedDate ?? value.requestedDate,
    currentlyVisibleDate: identical(currentlyVisibleDate, nullStateNoChange) ? value.currentlyVisibleDate : currentlyVisibleDate as DateTime?,
    meals: meals ?? value.meals,
    isLoading: isLoading ?? value.isLoading,
    error: identical(error, nullStateNoChange) ? value.error : error as String?,
  );
}
