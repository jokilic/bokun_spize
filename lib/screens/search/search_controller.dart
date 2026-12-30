import 'dart:async';
import 'dart:developer';

import 'package:easy_localization/easy_localization.dart';
import 'package:get_it/get_it.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/meal/meal.dart';
import '../../services/firebase_service.dart';
import '../../services/remote_config_service.dart';
import '../../services/speech_to_text_service.dart';
import '../../util/crashlytics.dart';
import '../../util/null_state.dart';
import '../../util/search.dart';
import '../../util/tracking.dart';

class SearchController extends ValueNotifier<({String query, List<Meal> meals, bool isLoading, String? error})> implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;
  final RemoteConfigService remoteConfig;
  final SpeechToTextService speechToText;
  final String languageCode;

  SearchController({
    required this.firebase,
    required this.remoteConfig,
    required this.speechToText,
    required this.languageCode,
  }) : super((
         query: '',
         meals: const [],
         isLoading: false,
         error: null,
       ));

  ///
  /// INIT
  ///

  void init() {
    remoteConfig.addListener(onSearchSettingsChanged);
    textEditingController.addListener(onSearchTextChanged);
    focusNode.addListener(stopSpeechToTextIfTextFieldFocused);
  }

  ///
  /// DISPOSE
  ///

  @override
  void onDispose() {
    remoteConfig.removeListener(onSearchSettingsChanged);
    isDisposed = true;
    searchVersion++;
    searchDebounce?.cancel();

    /// Stop listener & update `state`
    if (speechToText.value.isListening) {
      speechToText.stopListening();
    }

    speechToText.updateState(
      isListening: false,
    );

    /// Dispose [TextEditingController]
    textEditingController
      ..removeListener(onSearchTextChanged)
      ..dispose();

    /// Dispose [FocusNode]
    focusNode
      ..removeListener(stopSpeechToTextIfTextFieldFocused)
      ..dispose();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  final minimumFuzzyScore = 80;

  late final textEditingController = TextEditingController();
  late final focusNode = FocusNode();

  Timer? searchDebounce;
  Future<List<Meal>?>? mealsRequest;

  var searchVersion = 0;
  var hasRecordedSearchOutcome = false;
  var isDisposed = false;

  late int minimumSearchLength = remoteConfig.value.minimumSearchLength;
  late Duration searchDelay = remoteConfig.value.searchDelay;

  ///
  /// METHODS
  ///

  /// Reevaluate the current query when its eligibility or pending delay changes
  void onSearchSettingsChanged() {
    final settings = remoteConfig.value;
    final wasEligible = value.query.characters.length >= minimumSearchLength;
    final delayChanged = searchDelay != settings.searchDelay;

    minimumSearchLength = settings.minimumSearchLength;
    searchDelay = settings.searchDelay;

    if (wasEligible != (value.query.characters.length >= minimumSearchLength) || (delayChanged && searchDebounce?.isActive == true)) {
      scheduleSearch(value.query);
    }
  }

  /// Triggered when the user types something
  void onSearchTextChanged() {
    /// Calculate proper `query`
    final query =
        normalizeString(
          textEditingController.text,
        ).replaceAll(
          RegExp(r'\s+'),
          ' ',
        );

    if (isDisposed || query == value.query) {
      return;
    }

    scheduleSearch(query);
  }

  /// Invalidate outstanding results and debounce the latest eligible query
  void scheduleSearch(String query) {
    searchDebounce?.cancel();
    searchVersion++;
    hasRecordedSearchOutcome = false;

    /// Check if search should happen
    final canSearch = query.characters.length >= minimumSearchLength;

    /// Update state
    updateState(
      query: query,
      meals: const [],
      isLoading: canSearch,
      error: null,
    );

    /// Restart debounce
    if (canSearch) {
      searchDebounce = Timer(
        searchDelay,
        searchMeals,
      );
    }
  }

  /// Triggers search logic
  Future<void> searchMeals() async {
    /// Cancel debounce
    searchDebounce?.cancel();

    if (isDisposed || value.query.characters.length < minimumSearchLength) {
      return;
    }

    /// A retry after a failed fetch is a new attempt even if the text did not change
    if (value.error != null) {
      hasRecordedSearchOutcome = false;
    }
    final query = value.query;
    final version = ++searchVersion;

    /// Update state
    updateState(
      query: query,
      meals: const [],
      isLoading: true,
      error: null,
    );

    try {
      /// Get `meals` from [Firebase]
      mealsRequest ??= firebase.getMeals(
        languageCode: languageCode,
      );
      final meals = await mealsRequest;

      if (isDisposed || version != searchVersion) {
        return;
      }

      if (meals == null) {
        showMealSearchError(query);
        return;
      }

      final terms = tokenizeString(query);
      final matches = <({Meal meal, int score})>[];

      for (final meal in meals) {
        /// Ignore loading meals
        if (meal.isLoading || terms.isEmpty) {
          continue;
        }

        /// Include meal names, original texts and foods
        final searchableText = [
          meal.name ?? '',
          meal.originalText ?? '',
          ...?meal.foods?.map(
            (food) => food.name,
          ),
        ].join(' ');

        /// Calculate result scores
        final scores = terms
            .map(
              (term) => getFuzzyScore(
                term,
                searchableText,
              ),
            )
            .toList();

        /// Require every term to match so unrelated words cannot inflate the total score
        if (scores.every((score) => score >= minimumFuzzyScore)) {
          matches.add(
            (
              meal: meal,
              score: scores.fold<int>(
                0,
                (total, score) => total + score,
              ),
            ),
          );
        }
      }

      /// Show the strongest matches first and prefer recent meals when scores are equal
      matches.sort(
        (a, b) {
          final scoreOrder = b.score.compareTo(a.score);

          return scoreOrder != 0
              ? scoreOrder
              : b.meal.mealDateTime.compareTo(
                  a.meal.mealDateTime,
                );
        },
      );

      /// Generate `results`
      final results = matches
          .map(
            (match) => match.meal,
          )
          .toList();

      recordSearchOutcome(
        results.isEmpty ? 'empty' : 'results',
      );

      /// Update state with `results`
      updateState(
        query: query,
        meals: results,
        isLoading: false,
        error: null,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'meal_search',
      );

      if (isDisposed || version != searchVersion) {
        return;
      }

      log(
        'Searching meals failed',
        error: error,
      );
      showMealSearchError(query);
    }
  }

  /// Records one outcome for each completed search without sending the query
  void recordSearchOutcome(String outcome) {
    if (hasRecordedSearchOutcome) {
      return;
    }

    hasRecordedSearchOutcome = true;

    track(
      AnalyticsEvent.mealSearchCompleted,
      parameters: {
        'outcome': outcome,
      },
    );
  }

  /// Clears the failed request so the next search can retry the fetch
  void showMealSearchError(String query) {
    recordSearchOutcome('error');
    mealsRequest = null;
    updateState(
      query: query,
      meals: const [],
      isLoading: false,
      error: 'mealsCouldNotBeLoaded'.tr(),
    );
  }

  /// Removes a deleted meal from the visible results and invalidates cached meals
  void removeMeal(Meal meal) {
    if (isDisposed) {
      return;
    }

    mealsRequest = null;

    updateState(
      meals: value.meals
          .where(
            (result) => result.id != meal.id,
          )
          .toList(),
    );
  }

  /// Stop speech recognition if [TextField] becomes active
  Future<void> stopSpeechToTextIfTextFieldFocused() async {
    if (!focusNode.hasFocus) {
      return;
    }

    await stopSpeechToTextIfListening();
  }

  /// Stop speech recognition when the user starts editing text manually
  Future<void> stopSpeechToTextIfListening() async {
    if (!speechToText.value.isListening) {
      return;
    }

    await speechToText.stopListening();
  }

  /// Triggered when the user presses [SpeechToText] button
  Future<void> onSpeechToTextPressed({
    required String languageCode,
    required bool speechToTextAvailable,
  }) async {
    if (!speechToTextAvailable) {
      await speechToText.loadSpeechToText();
    }

    if (isDisposed) {
      return;
    }

    /// Save current [TextEditingController] text
    final currentText = textEditingController.text;

    /// [SpeechToText] was disabled, start listening
    if (!speechToText.value.isListening) {
      await speechToText.startListening(
        onResult: (words) {
          if (isDisposed) {
            return;
          }

          /// Add new `words` to [TextEditingController]
          if (currentText.isNotEmpty) {
            textEditingController.text = '$currentText $words';
          } else {
            textEditingController.text = words;
          }
        },
        locale: languageCode,
        surface: VoiceInputSurface.search,
      );
    }
    /// [SpeechToText] was enabled, stop listening
    else {
      await speechToText.stopListening();
    }
  }

  /// Updates `state`
  void updateState({
    String? query,
    List<Meal>? meals,
    bool? isLoading,
    Object? error = nullStateNoChange,
  }) => value = (
    query: query ?? value.query,
    meals: meals != null ? List<Meal>.unmodifiable(meals) : value.meals,
    isLoading: isLoading ?? value.isLoading,
    error: identical(error, nullStateNoChange) ? value.error : error as String?,
  );
}
