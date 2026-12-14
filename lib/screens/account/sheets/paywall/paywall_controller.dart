import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../services/subscriptions_service.dart';
import '../../../../util/null_state.dart';

enum PaywallPlansStatus {
  loading,
  empty,
  error,
  success,
}

typedef PaywallState = ({
  PaywallPlansStatus plansStatus,
  List<Package> packages,
  String? selectedPackageId,
  bool isBilling,
  String? feedbackKey,
});

class PaywallController extends ValueNotifier<PaywallState> {
  ///
  /// CONSTRUCTOR
  ///

  final SubscriptionsService subscriptions;

  PaywallController({
    required this.subscriptions,
  }) : super((
         plansStatus: PaywallPlansStatus.empty,
         packages: const [],
         selectedPackageId: null,
         isBilling: false,
         feedbackKey: null,
       ));

  ///
  /// INIT
  ///

  void init() {
    loadPlans();
  }

  ///
  /// DISPOSE
  ///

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
  /// GETTERS
  ///

  /// Uses the first package when no available plan has been selected
  Package? get selectedPackage =>
      value.packages
          .where(
            (package) => package.identifier == value.selectedPackageId,
          )
          .firstOrNull ??
      value.packages.firstOrNull;

  ///
  /// METHODS
  ///

  /// Loads available plans and publishes the resulting view state
  Future<void> loadPlans() async {
    if (isDisposed || value.isBilling || value.plansStatus == PaywallPlansStatus.loading) {
      return;
    }

    updateState(
      plansStatus: PaywallPlansStatus.loading,
    );

    try {
      final packages = await subscriptions.getAvailablePackages();

      updateState(
        plansStatus: packages.isEmpty ? PaywallPlansStatus.empty : PaywallPlansStatus.success,
        packages: packages,
      );
    } catch (_) {
      updateState(
        plansStatus: PaywallPlansStatus.error,
        packages: const [],
      );
    }
  }

  /// Updates the plan selection while checkout is idle
  void selectPackage(String? identifier) {
    if (!value.isBilling && identifier != null) {
      updateState(
        selectedPackageId: identifier,
      );
    }
  }

  /// Purchases the selected plan and reports whether access is active
  Future<bool> purchaseSelectedPackage() async {
    final package = selectedPackage;

    if (package == null) {
      return false;
    }

    return runBillingAction(
      () => subscriptions.purchasePackage(package),
      inactiveKey: 'paywallPurchaseInactive',
      failureKey: 'paywallPurchaseFailed',
    );
  }

  /// Restores store purchases and reports whether access is active
  Future<bool> restorePurchases() => runBillingAction(
    () async => await subscriptions.restorePurchases() ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive,
    inactiveKey: 'paywallNoPurchasesToRestore',
    failureKey: 'paywallRestoreFailed',
  );

  /// Serializes paywall billing actions and publishes feedback for the result
  Future<bool> runBillingAction(
    Future<SubscriptionPurchaseResult> Function() action, {
    required String inactiveKey,
    required String failureKey,
  }) async {
    if (isDisposed || value.isBilling) {
      return false;
    }

    updateState(
      isBilling: true,
      feedbackKey: null,
    );

    String? feedbackKey;

    try {
      final result = await action();

      feedbackKey = switch (result) {
        SubscriptionPurchaseResult.subscriptionActive || SubscriptionPurchaseResult.cancelled => null,
        SubscriptionPurchaseResult.subscriptionInactive => inactiveKey,
        SubscriptionPurchaseResult.pending => 'paywallPurchasePending',
      };

      return !isDisposed && result == SubscriptionPurchaseResult.subscriptionActive;
    } catch (_) {
      feedbackKey = failureKey;
      return false;
    } finally {
      updateState(
        isBilling: false,
        feedbackKey: feedbackKey,
      );
    }
  }

  /// Updates `state`
  void updateState({
    PaywallPlansStatus? plansStatus,
    List<Package>? packages,
    String? selectedPackageId,
    bool? isBilling,
    Object? feedbackKey = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      plansStatus: plansStatus ?? value.plansStatus,
      packages: packages ?? value.packages,
      selectedPackageId: selectedPackageId ?? value.selectedPackageId,
      isBilling: isBilling ?? value.isBilling,
      feedbackKey: identical(feedbackKey, nullStateNoChange) ? value.feedbackKey : feedbackKey as String?,
    );
  }
}
