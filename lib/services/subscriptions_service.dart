import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../util/crashlytics.dart';

/// Outcomes the subscription screen can handle after checkout
enum SubscriptionPurchaseResult { premiumActive, premiumInactive, cancelled, pending }

class SubscriptionsService {
  ///
  /// INIT
  ///

  /// Configures the RevenueCat Test Store for debug builds on iOS and Android
  Future<void> init() async {
    if (!kDebugMode || kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    try {
      await Purchases.configure(
        PurchasesConfiguration(testStoreApiKey),
      );
      isAvailable = true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'RevenueCat initialization failed',
      );
    }
  }

  ///
  /// VARIABLES
  ///

  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';
  final premiumEntitlementId = 'premium';

  var isAvailable = false;

  ///
  /// METHODS
  ///

  /// Checks `Premium` access using the latest customer info available to the SDK
  Future<bool> hasPremiumAccess() async {
    ensureAvailable();
    final customerInfo = await Purchases.getCustomerInfo();
    return hasPremiumEntitlement(customerInfo);
  }

  /// Checks whether `RevenueCat` reports the app's `Premium` entitlement as active
  bool hasPremiumEntitlement(CustomerInfo customerInfo) => customerInfo.entitlements.active.containsKey(premiumEntitlementId);

  /// Prevents billing calls when RevenueCat has not been initialized
  void ensureAvailable() {
    if (!isAvailable) {
      throw StateError('Subscriptions are unavailable');
    }
  }

  /// Loads packages from the current offering, including their localized prices
  Future<List<Package>> getAvailablePackages() async {
    ensureAvailable();
    final offerings = await Purchases.getOfferings();
    return offerings.current?.availablePackages ?? const <Package>[];
  }

  /// Opens checkout and reports Premium access, cancellation, or a pending payment
  Future<SubscriptionPurchaseResult> purchasePackage(Package package) async {
    ensureAvailable();

    try {
      final result = await Purchases.purchase(
        PurchaseParams.package(package),
      );

      return hasPremiumEntitlement(result.customerInfo) ? SubscriptionPurchaseResult.premiumActive : SubscriptionPurchaseResult.premiumInactive;
    } on PlatformException catch (error) {
      switch (PurchasesErrorHelper.getErrorCode(error)) {
        case PurchasesErrorCode.purchaseCancelledError:
          return SubscriptionPurchaseResult.cancelled;
        case PurchasesErrorCode.paymentPendingError:
          return SubscriptionPurchaseResult.pending;
        default:
          rethrow;
      }
    }
  }

  /// Restores previous purchases on request and returns whether Premium is active
  Future<bool> restorePurchases() async {
    ensureAvailable();
    final customerInfo = await Purchases.restorePurchases();
    return hasPremiumEntitlement(customerInfo);
  }
}
