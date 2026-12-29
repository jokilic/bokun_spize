import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../constants/constants.dart';
import '../../../../models/plus_offer.dart';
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
  managementFailed,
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
         offer: null,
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
  /// GETTERS
  ///

  /// Ignore taps and pending results from an earlier account
  bool isCurrentSubscriber(int revision) => !isDisposed && revision == subscriptions.accountRevision && subscriptions.currentStatus == SubscriptionStatus.subscribed;

  /// Use the device store for the purchase disclosure and RevenueCat Test Store
  String get platformSubscriptionsUrl => defaultTargetPlatform == TargetPlatform.iOS ? appleSubscriptionsUrl : googleSubscriptionsUrl;

  ///
  /// METHODS
  ///

  /// Load an offering only once per free session and discard previous account results
  void syncPackage() {
    if (subscriptions.currentStatus != SubscriptionStatus.free) {
      packageRevision = null;
      updateState(
        packageStatus: PaywallPackageStatus.empty,
        offer: null,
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
      offer: null,
    );

    try {
      /// Get package from `SubscriptionsService`
      final offer = await subscriptions.getAvailableOffer();

      if (revision != packageRevision) {
        return;
      }

      /// Update `state`
      updateState(
        packageStatus: offer == null ? PaywallPackageStatus.empty : PaywallPackageStatus.success,
        offer: offer,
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

  /// Try the customer's link first, then the store that billed them
  Future<PaywallBillingResult> openManagement({required int revision}) async {
    const noFeedback = (isActive: false, feedback: null);
    final plus = subscriptions.value.plus;

    if (value.isBillingInProgress || plus == null || !isCurrentSubscriber(revision)) {
      return noFeedback;
    }

    final fallback = switch (plus.store) {
      Store.appStore || Store.macAppStore => appleSubscriptionsUrl,
      Store.playStore => googleSubscriptionsUrl,
      Store.testStore => platformSubscriptionsUrl,
      _ => null,
    };

    updateState(
      isBillingInProgress: true,
    );

    try {
      /// Avoid launching the same store link twice
      for (final link in {?plus.managementUrl, ?fallback}) {
        if (!isCurrentSubscriber(revision)) {
          return noFeedback;
        }

        final url = Uri.tryParse(link);
        if (url == null || url.scheme != 'https' || url.host.isEmpty) {
          continue;
        }

        try {
          if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
            return noFeedback;
          }
        } catch (_) {
          /// Continue to the store fallback if the platform rejects the link
        }
      }

      return isCurrentSubscriber(revision)
          ? (
              isActive: false,
              feedback: PaywallFeedback.managementFailed,
            )
          : noFeedback;
    } finally {
      updateState(
        isBillingInProgress: false,
      );

      if (!isDisposed) {
        syncPackage();
      }
    }
  }

  /// Purchases `Bite+` and reports whether access is active
  Future<PaywallBillingResult> purchasePackage() async {
    final offer = value.offer;

    /// No package, return
    if (offer == null || subscriptions.currentStatus != SubscriptionStatus.free || packageRevision != subscriptions.accountRevision) {
      return (isActive: false, feedback: null);
    }

    /// Trigger package purchase with `feedback` updates
    return runBillingAction(
      () async => await subscriptions.purchasePackage(offer),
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
    Object? offer = nullStateNoChange,
    bool? isBillingInProgress,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      packageStatus: packageStatus ?? value.packageStatus,
      offer: identical(offer, nullStateNoChange) ? value.offer : offer as PlusOffer?,
      isBillingInProgress: isBillingInProgress ?? value.isBillingInProgress,
    );
  }
}
