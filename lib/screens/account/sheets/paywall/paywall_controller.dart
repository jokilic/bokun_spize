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
       ));

  ///
  /// INIT
  ///

  /// Load `RevenueCat` when the sheet opens
  void init() {
    subscriptions.addListener(syncPackage);
    syncPackage();
  }

  ///
  /// DISPOSE
  ///

  /// Ignores pending billing updates after the sheet closes
  @override
  void onDispose() {
    subscriptions.removeListener(syncPackage);
    isDisposed = true;
    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  var isDisposed = false;
  int? packageRevision;

  ///
  /// METHODS
  ///

  /// Load an offering only once per free session and discard previous account results
  void syncPackage() {
    if (subscriptions.currentStatus != SubscriptionStatus.free) {
      packageRevision = null;
      updateState(
        packageStatus: PaywallPackageStatus.empty,
        package: null,
      );
      return;
    }

    if (packageRevision != subscriptions.accountRevision && !value.isBillingInProgress) {
      packageRevision = subscriptions.accountRevision;
      loadPackage();
    }
  }

  /// Load `RevenueCat` package and update `state`
  Future<void> loadPackage() async {
    /// Already loading or working, return
    if (isDisposed || value.isBillingInProgress || value.packageStatus == PaywallPackageStatus.loading) {
      return;
    }

    final revision = packageRevision;

    /// Update `state` to loading
    updateState(
      packageStatus: PaywallPackageStatus.loading,
      package: null,
    );

    try {
      /// Get package from `SubscriptionsService`
      final package = await subscriptions.getAvailablePackage();

      if (revision != packageRevision) {
        return;
      }

      /// Update `state`
      updateState(
        packageStatus: package == null ? PaywallPackageStatus.empty : PaywallPackageStatus.success,
        package: package,
      );
    }
    /// Error happened, update `state`
    catch (_) {
      if (revision != packageRevision) {
        return;
      }

      updateState(
        packageStatus: PaywallPackageStatus.error,
      );
    }
  }

  /// Purchases `Bite+` and reports whether access is active
  Future<PaywallBillingResult> purchasePackage() async {
    final package = value.package;

    /// No package, return
    if (package == null || subscriptions.currentStatus != SubscriptionStatus.free || packageRevision != subscriptions.accountRevision) {
      return (isActive: false, feedback: null);
    }

    /// Trigger package purchase with `feedback` updates
    return runBillingAction(
      () async => await subscriptions.purchasePackage(package),
      inactiveFeedback: PaywallFeedback.purchaseInactive,
      failureFeedback: PaywallFeedback.purchaseFailed,
    );
  }

  /// Trigger restore purchase with `feedback` updates
  Future<PaywallBillingResult> restorePurchases() => runBillingAction(
    () async {
      final success = await subscriptions.restorePurchases();

      return success ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive;
    },
    inactiveFeedback: PaywallFeedback.noPurchasesToRestore,
    failureFeedback: PaywallFeedback.restoreFailed,
  );

  /// Run paywall billing action and update `feedback`
  Future<PaywallBillingResult> runBillingAction(
    Future<SubscriptionPurchaseResult> Function() action, {
    required PaywallFeedback inactiveFeedback,
    required PaywallFeedback failureFeedback,
  }) async {
    /// Already working or disposed, return
    if (isDisposed || value.isBillingInProgress) {
      return (
        isActive: false,
        feedback: null,
      );
    }

    final revision = subscriptions.accountRevision;
    updateState(
      isBillingInProgress: true,
    );

    try {
      final result = await action();
      if (revision != subscriptions.accountRevision) {
        return (isActive: false, feedback: null);
      }

      return (
        isActive: !isDisposed && result == SubscriptionPurchaseResult.subscriptionActive,
        feedback: switch (result) {
          SubscriptionPurchaseResult.subscriptionActive || SubscriptionPurchaseResult.cancelled => null,
          SubscriptionPurchaseResult.subscriptionInactive => inactiveFeedback,
          SubscriptionPurchaseResult.pending => PaywallFeedback.purchasePending,
        },
      );
    } catch (_) {
      return (
        isActive: false,
        feedback: revision == subscriptions.accountRevision ? failureFeedback : null,
      );
    } finally {
      updateState(
        isBillingInProgress: false,
      );
      if (!isDisposed) {
        syncPackage();
      }
    }
  }

  /// Updates `state`
  void updateState({
    PaywallPackageStatus? packageStatus,
    Object? package = nullStateNoChange,
    bool? isBillingInProgress,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      packageStatus: packageStatus ?? value.packageStatus,
      package: identical(package, nullStateNoChange) ? value.package : package as Package?,
      isBillingInProgress: isBillingInProgress ?? value.isBillingInProgress,
    );
  }
}
