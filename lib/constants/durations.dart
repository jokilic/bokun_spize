class BokunSpizeDurations {
  static const animation = Duration(milliseconds: 250);
  static const stateTransition = Duration(milliseconds: 350);
  static const stateTransitionStagger = Duration(milliseconds: 40);
  static const shimmer = Duration(milliseconds: 1500);
  static const speechToTextShimmer = Duration(milliseconds: 1250);
  static const loadingSpinnerAnimation = Duration(seconds: 5);
  static const loadingMealsCutoff = Duration(minutes: 5);

  static const notificationRegistrationRetryDelays = [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
  ];
}
