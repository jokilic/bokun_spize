import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../constants/constants.dart';
import '../../../../models/plus_offer.dart';
import '../../../../services/subscriptions_service.dart';
import '../../../../util/crashlytics.dart';
import '../../../../util/null_state.dart';
import '../../../../util/tracking.dart';
import '../../../../util/typedefs.dart';

enum PaywallSource { account, aiMeal, weights, walks }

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

class PaywallController extends ValueNotifier<PaywallState> {
  ///
  /// CONSTRUCTOR
  ///

  final SubscriptionsService subscriptions;
  final PaywallSource source;
  final duration = Stopwatch();

  PaywallController({
    required this.source,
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
    duration.start();
    track(
      AnalyticsEvent.paywallOpened,
      parameters: {
        'source': source.name,
      },
    );
    if (source == PaywallSource.aiMeal) {
      track(
        AnalyticsEvent.aiUpgradePrompted,
        parameters: {
          'source': source.name,
        },
      );
    }
    subscriptions.addListener(syncPackage);
    syncPackage();
  }

  ///
  /// DISPOSE
  ///

  /// Ignores pending billing updates after the sheet closes
  @override
  void dispose() {
    duration.stop();
    track(
      AnalyticsEvent.paywallClosed,
      parameters: {
        'source': source.name,
        'duration_ms': duration.elapsedMilliseconds,
      },
    );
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

  /// Decode only valid RevenueCat codes so unrelated platform errors cannot break checkout
  String billingFailureReason(Object error) {
    if (error is! PlatformException) {
      return 'request';
    }
    final code = int.tryParse(error.code);
    if (code == null || code < 0 || code >= PurchasesErrorCode.values.length) {
      return 'platform';
    }
    return PurchasesErrorHelper.getErrorCode(error).name;
  }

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
  Future<void> loadPackage({bool retry = false}) async {
    /// Already loading or working, return
    if (isDisposed || value.isBillingInProgress || value.packageStatus == PaywallPackageStatus.loading) {
      return;
    }

    if (retry) {
      track(
        AnalyticsEvent.paywallRetry,
        parameters: {
          'source': source.name,
        },
      );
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

      if (isDisposed || revision != packageRevision) {
        return;
      }

      if (offer == null) {
        track(
          AnalyticsEvent.paywallOfferFailed,
          parameters: {
            'source': source.name,
            'reason': 'empty',
          },
        );
        final error = StateError('Missing monthly package');
        reportHandledError(
          error: error,
          stackTrace: StackTrace.current,
          reason: 'paywall_offer_empty',
          information: [
            source.name,
            billingFailureReason(error),
          ],
        );
      } else {
        track(
          AnalyticsEvent.paywallOfferLoaded,
          parameters: {
            'source': source.name,
            'product_id': offer.package.storeProduct.identifier,
            'has_discount': offer.discount == null ? 0 : 1,
          },
        );
      }
      updateState(
        packageStatus: offer == null ? PaywallPackageStatus.empty : PaywallPackageStatus.success,
        offer: offer,
      );
    }
    /// Error happened, update `state`
    catch (error, stackTrace) {
      if (isDisposed || revision != packageRevision) {
        return;
      }

      final failureReason = billingFailureReason(error);
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'paywall_offer',
        information: [
          source.name,
          failureReason,
        ],
      );
      track(
        AnalyticsEvent.paywallOfferFailed,
        parameters: {
          'source': source.name,
          'reason': failureReason,
        },
      );
      updateState(
        packageStatus: PaywallPackageStatus.error,
      );
    }
  }

  /// Report one outcome for the entire management action, including any store fallback
  Future<bool> launchManagement(Set<String> links, {int? revision}) async {
    final launchRevision = revision ?? subscriptions.accountRevision;

    Object? failure;
    StackTrace? trace;
    for (final link in links) {
      if (isDisposed || launchRevision != subscriptions.accountRevision || revision != null && !isCurrentSubscriber(revision)) {
        return false;
      }
      final url = Uri.tryParse(link);
      if (url == null || url.scheme != 'https' || url.host.isEmpty) {
        continue;
      }

      try {
        if (await launchUrl(url, mode: LaunchMode.externalApplication)) {
          if (launchRevision == subscriptions.accountRevision) {
            subscriptions.refreshAfterManagement = true;
          }

          track(
            AnalyticsEvent.subscriptionManagementOpened,
            parameters: {
              'source': source.name,
            },
          );
          return true;
        }
      } catch (error, stackTrace) {
        failure = error;
        trace = stackTrace;
      }
    }

    track(
      AnalyticsEvent.subscriptionManagementFailed,
      parameters: {
        'source': source.name,
      },
    );
    reportHandledError(
      error: failure ?? StateError('Store unavailable'),
      stackTrace: trace ?? StackTrace.current,
      reason: 'subscription_management',
      information: [
        source.name,
      ],
    );
    return false;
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
      final opened = await launchManagement({?plus.managementUrl, ?fallback}, revision: revision);
      if (opened) {
        return noFeedback;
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
      offer: offer,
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
    PlusOffer? offer,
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

    final product = offer?.package.storeProduct;
    final parameters = <String, Object>{if (product != null) 'product_id': product.identifier};
    track(
      product == null ? AnalyticsEvent.restoreStarted : AnalyticsEvent.purchaseStarted,
      parameters: {
        'source': source.name,
        ...parameters,
      },
    );
    try {
      final result = await action();
      if (revision != subscriptions.accountRevision) {
        return (isActive: false, feedback: null);
      }

      if (product == null) {
        track(
          AnalyticsEvent.restoreCompleted,
          parameters: {
            'source': source.name,
            'result': result == SubscriptionPurchaseResult.subscriptionActive ? 'active' : 'empty',
          },
        );
      } else {
        final event = switch (result) {
          SubscriptionPurchaseResult.subscriptionActive => AnalyticsEvent.purchaseCompleted,
          SubscriptionPurchaseResult.subscriptionInactive => AnalyticsEvent.purchaseFailed,
          SubscriptionPurchaseResult.cancelled => AnalyticsEvent.purchaseCancelled,
          SubscriptionPurchaseResult.pending => AnalyticsEvent.purchasePending,
        };
        track(
          event,
          parameters: {
            'source': source.name,
            ...parameters,
            if (event == AnalyticsEvent.purchaseFailed) 'reason': 'inactive',
            if (event == AnalyticsEvent.purchaseCompleted) ...{
              'currency': product.currencyCode,
              'value': offer!.checkoutPrice,
            },
          },
        );
      }
      return (
        isActive: !isDisposed && result == SubscriptionPurchaseResult.subscriptionActive,
        feedback: switch (result) {
          SubscriptionPurchaseResult.subscriptionActive || SubscriptionPurchaseResult.cancelled => null,
          SubscriptionPurchaseResult.subscriptionInactive => inactiveFeedback,
          SubscriptionPurchaseResult.pending => PaywallFeedback.purchasePending,
        },
      );
    } catch (error, stackTrace) {
      if (revision == subscriptions.accountRevision) {
        final failureReason = billingFailureReason(error);
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: product == null ? 'restore_purchases' : 'purchase_package',
          information: [
            source.name,
            failureReason,
          ],
        );
        track(
          product == null ? AnalyticsEvent.restoreFailed : AnalyticsEvent.purchaseFailed,
          parameters: {
            'source': source.name,
            ...parameters,
            'reason': failureReason,
          },
        );
      }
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
