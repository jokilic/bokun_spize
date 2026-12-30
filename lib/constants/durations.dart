class BokunSpizeDurations {
  static const animation = Duration(milliseconds: 250);
  static const stateTransition = Duration(milliseconds: 350);
  static const stateTransitionStagger = Duration(milliseconds: 500);
  static const shimmer = Duration(milliseconds: 1500);
  static const speechToTextShimmer = Duration(milliseconds: 1250);
  static const stepsRefreshInterval = Duration(seconds: 2);
  static const searchDelay = Duration(milliseconds: 350);
  static const firebaseTimeout = Duration(seconds: 5);
  static const loadingSpinnerAnimation = Duration(seconds: 5);
  static const loadingMealsCutoff = Duration(minutes: 5);
  static const week = Duration(days: 7);
  static const speechListenFor = Duration(minutes: 5);
  static const speechPauseFor = Duration(seconds: 30);
  static const speechPhrasePause = Duration(milliseconds: 1500);

  static const notificationRegistrationRetryDelays = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];
}
