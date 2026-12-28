import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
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

class PaywallController extends ValueNotifier<PaywallState> implements Disposable {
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

  /// Load `RevenueCat` when the sheet opens
  void init() {
    loadPackage();
  }

  ///
  /// DISPOSE
  ///

  /// Ignores pending billing updates after the sheet closes
  @override
  void onDispose() {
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

  /// Load `RevenueCat` package and update `state`
  Future<void> loadPackage() async {
    /// Already loading or working, return
    if (isDisposed || value.isBillingInProgress || value.packageStatus == PaywallPackageStatus.loading) {
      return;
    }

    /// Update `state` to loading
    updateState(
      packageStatus: PaywallPackageStatus.loading,
      package: null,
    );

    try {
      /// Get package from `SubscriptionsService`
      final package = await subscriptions.getAvailablePackage();

      // TODO
      await Future.delayed(const Duration(seconds: 3));

      /// Update `state`
      updateState(
        packageStatus: package == null ? PaywallPackageStatus.empty : PaywallPackageStatus.success,
        package: package,
      );

      await Future.delayed(const Duration(seconds: 3));
      updateState(
        packageStatus: PaywallPackageStatus.error,
      );
    }
    /// Error happened, update `state`
    catch (_) {
      updateState(
        packageStatus: PaywallPackageStatus.error,
      );
    }
  }

  /// Purchases `Bite+` and reports whether access is active
  Future<bool> purchasePackage() async {
    final package = value.package;

    /// No package, return
    if (package == null) {
      return false;
    }

    /// Trigger package purchase with `feedback` updates
    return runBillingAction(
      () async => await subscriptions.purchasePackage(package),
      inactiveFeedback: PaywallFeedback.purchaseInactive,
      failureFeedback: PaywallFeedback.purchaseFailed,
    );
  }

  /// Trigger restore purchase with `feedback` updates
  Future<bool> restorePurchases() => runBillingAction(
    () async {
      final success = await subscriptions.restorePurchases();

      return success ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive;
    },
    inactiveFeedback: PaywallFeedback.noPurchasesToRestore,
    failureFeedback: PaywallFeedback.restoreFailed,
  );

  /// Run paywall billing action and update `feedback`
  Future<bool> runBillingAction(
    Future<SubscriptionPurchaseResult> Function() action, {
    required PaywallFeedback inactiveFeedback,
    required PaywallFeedback failureFeedback,
  }) async {
    /// Already working or disposed, return
    if (isDisposed || value.isBillingInProgress) {
      return false;
    }

    /// Update loading `state`
    updateState(
      isBillingInProgress: true,
      feedbackMessage: null,
    );

    PaywallFeedback? feedbackMessage;

    try {
      /// Trigger passed `action`
      final result = await action();

      /// Generate proper `feedbackMessage` depending on the `result`
      feedbackMessage = switch (result) {
        SubscriptionPurchaseResult.subscriptionActive || SubscriptionPurchaseResult.cancelled => null,
        SubscriptionPurchaseResult.subscriptionInactive => inactiveFeedback,
        SubscriptionPurchaseResult.pending => PaywallFeedback.purchasePending,
      };

      return !isDisposed && result == SubscriptionPurchaseResult.subscriptionActive;
    } catch (_) {
      /// Error happened, update `feedbackMessage`
      feedbackMessage = failureFeedback;
      return false;
    } finally {
      /// Update loading `state` & `feedbackMessage`
      updateState(
        isBillingInProgress: false,
        feedbackMessage: feedbackMessage,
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
