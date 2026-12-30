import 'dart:developer';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../util/crashlytics.dart';
import '../util/speech_transcript.dart';
import '../util/tracking.dart';
import 'remote_config_service.dart';

class SpeechToTextService extends ValueNotifier<({SpeechToText? speechToText, bool available, bool isListening})> {
  ///
  /// CONSTRUCTOR
  ///

  final RemoteConfigService remoteConfig;

  SpeechToTextService({
    required this.remoteConfig,
  }) : super((
         speechToText: null,
         available: false,
         isListening: false,
       ));

  ///
  /// VARIABLES
  ///

  VoiceInputSurface? activeAnalyticsSurface;
  var hasRecognizedSpeech = false;
  var startRecorded = false;
  var isStopping = false;

  ///
  /// METHODS
  ///

  /// Expose the microphone controls independently of the recognition engine
  ({bool available, bool isListening}) get microphoneState => (
    available: value.available,
    isListening: value.isListening,
  );

  /// Loads speech to text used throughout the app
  Future<void> loadSpeechToText() async {
    try {
      final speechToText = value.speechToText ?? SpeechToText();

      final available = await speechToText.initialize(
        debugLogging: kDebugMode,
        onStatus: (status) {
          switch (status) {
            /// Speech recognition begins
            case SpeechToText.listeningStatus:
              if (!startRecorded && activeAnalyticsSurface != null) {
                startRecorded = true;
                track(
                  AnalyticsEvent.voiceInputStarted,
                  parameters: {
                    'surface': activeAnalyticsSurface!.eventValue,
                  },
                );
              }
              updateState(
                isListening: true,
              );
              break;

            /// Speech recognition is no longer listening
            case SpeechToText.doneStatus:
              finishVoiceInput();
              continue stopped;
            stopped:
            case SpeechToText.notListeningStatus:
              updateState(
                isListening: false,
              );
              break;
          }
        },
        onError: (error) {
          /// Ignore repeated or late callbacks after the session has ended
          if (activeAnalyticsSurface == null) {
            return;
          }
          finishVoiceInput(
            outcome: switch (error.errorMsg) {
              'error_no_match' || 'error_speech_timeout' => 'empty',
              'error_request_cancelled' => 'cancelled',
              'error_permission' || 'error_insufficient_permissions' => 'denied',
              _ => 'error',
            },
          );
          if (error.errorMsg != 'error_no_match' && error.errorMsg != 'error_speech_timeout' && error.errorMsg != 'error_request_cancelled') {
            if (error.errorMsg == 'error_permission' || error.errorMsg == 'error_insufficient_permissions') {
              track(
                AnalyticsEvent.voicePermissionDenied,
              );
            } else {
              reportHandledError(
                error: error,
                stackTrace: StackTrace.current,
                reason: 'speech_recognition',
              );
            }
            log(
              'Speech recognition failed',
              error: error.errorMsg,
            );
          }

          updateState(
            isListening: false,
          );
        },
      );

      updateState(
        speechToText: speechToText,
        available: available,
      );
      if (!available) {
        final permitted = await speechToText.hasPermission;
        track(
          permitted ? AnalyticsEvent.voiceInitializationFailed : AnalyticsEvent.voicePermissionDenied,
        );
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'initialize_speech',
      );
      track(
        AnalyticsEvent.voiceInitializationFailed,
      );

      log(
        'Initializing speech recognition failed',
        error: error is PlatformException ? error.code : error.runtimeType,
      );
    }
  }

  /// Starts a speech recognition session
  Future<void> startListening({
    required Function(String words) onResult,
    required String locale,
    required VoiceInputSurface surface,
  }) async {
    final speech = value.speechToText;

    if (speech == null || !value.available) {
      track(
        AnalyticsEvent.voiceInputFinished,
        parameters: {
          'surface': surface.eventValue,
          'outcome': 'unavailable',
        },
      );
      return;
    }

    finishVoiceInput();
    startRecorded = false;
    activeAnalyticsSurface = surface;
    hasRecognizedSpeech = false;

    /// Use the same timing settings for the entire recording
    final settings = remoteConfig.value;
    final transcript = SpeechTranscript(
      phrasePause: settings.speechPhrasePause,
    );
    final session = Stopwatch()..start();

    try {
      await speech.listen(
        onResult: (result) {
          final words = transcript.update(
            recognizedWords: result.recognizedWords,
            elapsed: session.elapsed,
          );

          if (words.isEmpty) {
            return;
          }

          hasRecognizedSpeech = true;
          onResult(words);
        },
        listenOptions: SpeechListenOptions(
          listenFor: settings.speechListenFor,
          pauseFor: settings.speechPauseFor,
          localeId: locale,
          listenMode: ListenMode.dictation,
        ),
      );

      updateState(
        isListening: speech.isListening,
      );
    } catch (error, stackTrace) {
      if (activeAnalyticsSurface != null) {
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'start_speech',
        );
      }

      finishVoiceInput(
        outcome: 'error',
      );

      log(
        'Starting speech recognition failed',
        error: error is PlatformException ? error.code : error.runtimeType,
      );
    }
  }

  /// Records one recognition outcome without sending recognized speech
  void finishVoiceInput({String? outcome}) {
    final surface = activeAnalyticsSurface;
    if (surface == null) {
      return;
    }

    activeAnalyticsSurface = null;

    track(
      AnalyticsEvent.voiceInputFinished,
      parameters: {
        'surface': surface.eventValue,
        'outcome': outcome ?? (hasRecognizedSpeech ? 'recognized' : 'empty'),
      },
    );
  }

  /// Manually stop the speech recognition session
  Future<void> stopListening() async {
    final speech = value.speechToText;
    if (speech == null || isStopping) {
      return;
    }

    isStopping = true;
    try {
      await speech.stop();

      updateState(
        isListening: false,
      );
    } catch (error, stackTrace) {
      if (activeAnalyticsSurface != null) {
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'stop_speech',
        );
      }

      finishVoiceInput(
        outcome: 'error',
      );

      log(
        'Stopping speech recognition failed',
        error: error is PlatformException ? error.code : error.runtimeType,
      );
    } finally {
      isStopping = false;
    }
  }

  /// Updates state
  void updateState({
    SpeechToText? speechToText,
    bool? available,
    bool? isListening,
  }) => value = (
    speechToText: speechToText ?? value.speechToText,
    available: available ?? value.available,
    isListening: isListening ?? value.isListening,
  );
}
