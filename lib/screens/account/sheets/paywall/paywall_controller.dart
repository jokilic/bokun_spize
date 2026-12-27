import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../services/subscriptions_service.dart';
import '../../../../util/null_state.dart';
import '../../../../util/typedefs.dart';

enum PaywallPackageStatus {
  loading,
  empty,
  error,
  success,
}

enum PaywallFeedback {
  purchaseInactive,
  purchaseFailed,
  noPurchasesToRestore,
  restoreFailed,
  purchasePending,
}

class PaywallController extends ValueNotifier<PaywallState> {
  ///
  /// CONSTRUCTOR
  ///

  final SubscriptionsService subscriptions;

  PaywallController({
    required this.subscriptions,
  }) : super((
         packageStatus: PaywallPackageStatus.empty,
         package: null,
         isBillingInProgress: false,
         feedbackMessage: null,
       ));

  ///
  /// INIT
  ///

  /// Loads Bite+ when the sheet opens
  void init() {
    loadPackage();
  }

  ///
  /// DISPOSE
  ///

  /// Ignores pending billing updates after the sheet closes
  @override
  void dispose() {
    isDisposed = true;
    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;

  ///
  /// METHODS
  ///

  /// Loads the Bite+ package and publishes the resulting view state
  Future<void> loadPackage() async {
    if (isDisposed || value.isBillingInProgress || value.packageStatus == PaywallPackageStatus.loading) {
      return;
    }

    updateState(
      packageStatus: PaywallPackageStatus.loading,
      package: null,
    );

    try {
      final package = await subscriptions.getAvailablePackage();

      updateState(
        packageStatus: package == null ? PaywallPackageStatus.empty : PaywallPackageStatus.success,
        package: package,
      );
    } catch (_) {
      updateState(
        packageStatus: PaywallPackageStatus.error,
      );
    }
  }

  /// Purchases Bite+ and reports whether access is active
  Future<bool> purchasePackage() async {
    final package = value.package;

    if (package == null) {
      return false;
    }

    return runBillingAction(
      () => subscriptions.purchasePackage(package),
      inactiveFeedback: PaywallFeedback.purchaseInactive,
      failureFeedback: PaywallFeedback.purchaseFailed,
    );
  }

  /// Restores store purchases and reports whether access is active
  Future<bool> restorePurchases() => runBillingAction(
    () async => await subscriptions.restorePurchases() ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive,
    inactiveFeedback: PaywallFeedback.noPurchasesToRestore,
    failureFeedback: PaywallFeedback.restoreFailed,
  );

  /// Serializes paywall billing actions and publishes feedback for the result
  Future<bool> runBillingAction(
    Future<SubscriptionPurchaseResult> Function() action, {
    required PaywallFeedback inactiveFeedback,
    required PaywallFeedback failureFeedback,
  }) async {
    if (isDisposed || value.isBillingInProgress) {
      return false;
    }

    updateState(
      isBillingInProgress: true,
      feedbackMessage: null,
    );

    PaywallFeedback? feedback;

    try {
      final result = await action();

      feedback = switch (result) {
        SubscriptionPurchaseResult.subscriptionActive || SubscriptionPurchaseResult.cancelled => null,
        SubscriptionPurchaseResult.subscriptionInactive => inactiveFeedback,
        SubscriptionPurchaseResult.pending => PaywallFeedback.purchasePending,
      };

      return !isDisposed && result == SubscriptionPurchaseResult.subscriptionActive;
    } catch (_) {
      feedback = failureFeedback;
      return false;
    } finally {
      updateState(
        isBillingInProgress: false,
        feedbackMessage: feedback,
      );
    }
  }

  /// Updates `state`
  void updateState({
    PaywallPackageStatus? packageStatus,
    Object? package = nullStateNoChange,
    bool? isBillingInProgress,
    Object? feedbackMessage = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      packageStatus: packageStatus ?? value.packageStatus,
      package: identical(package, nullStateNoChange) ? value.package : package as Package?,
      isBillingInProgress: isBillingInProgress ?? value.isBillingInProgress,
      feedbackMessage: identical(feedbackMessage, nullStateNoChange) ? value.feedbackMessage : feedbackMessage as PaywallFeedback?,
    );
  }
}
