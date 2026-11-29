import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../util/crashlytics.dart';

/// Outcomes the subscription screen can handle after checkout
enum SubscriptionPurchaseResult {
  premiumActive,
  premiumInactive,
  cancelled,
  pending,
}

/// Account access as reported by RevenueCat
enum SubscriptionStatus {
  unknown,
  free,
  premium,
  unavailable,
}

class SubscriptionsService extends ValueNotifier<SubscriptionStatus> with WidgetsBindingObserver implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseAuth auth;

  SubscriptionsService({
    required this.auth,
  }) : super(SubscriptionStatus.unavailable);

  ///
  /// INIT
  ///

  /// Configures the mobile SDK and starts tracking the signed-in Firebase account
  Future<void> init() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    final platformApiKey = defaultTargetPlatform == TargetPlatform.iOS ? iosApiKey : androidApiKey;
    final apiKey = kDebugMode && platformApiKey.isEmpty ? testStoreApiKey : platformApiKey;
    if (apiKey.isEmpty || (!kDebugMode && apiKey.startsWith('test_'))) {
      return;
    }

    try {
      await Purchases.configure(
        PurchasesConfiguration(apiKey)..appUserID = auth.currentUser?.uid,
      );

      isAvailable = true;
      WidgetsBinding.instance.addObserver(this);
      authSubscription = auth.authStateChanges().listen(handleAccountChanged);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'RevenueCat initialization failed',
      );
    }
  }

  /// Refreshes access when returning from the store or another app
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && activeUid != null) {
      refreshStatus();
    }
  }

  ///
  /// DISPOSE
  ///

  @override
  Future<void> onDispose() async {
    WidgetsBinding.instance.removeObserver(this);
    isAvailable = false;
    accountRevision++;
    await authSubscription?.cancel();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  static const aiMealPremiumRequired = bool.fromEnvironment('AI_MEAL_PREMIUM_REQUIRED');
  static const iosApiKey = String.fromEnvironment('REVENUECAT_IOS_API_KEY');
  static const androidApiKey = String.fromEnvironment('REVENUECAT_ANDROID_API_KEY');

  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';
  final premiumEntitlementId = 'premium';

  var isAvailable = false;
  var accountRevision = 0;

  String? activeUid;
  StreamSubscription<User?>? authSubscription;
  Future<void> accountQueue = Future<void>.value();

  ///
  /// METHODS
  ///

  /// Clears the previous account's status before switching RevenueCat customers
  void handleAccountChanged(User? user) {
    final uid = user?.uid;
    activeUid = uid;
    final revision = ++accountRevision;
    value = uid == null ? SubscriptionStatus.unavailable : SubscriptionStatus.unknown;

    if (uid != null) {
      refreshStatus();
    } else {
      enqueue(
        () async {
          try {
            if (revision == accountRevision && auth.currentUser == null && !(await Purchases.isAnonymous)) {
              await Purchases.logOut();
            }
          } catch (error, stackTrace) {
            reportHandledError(
              error: error,
              stackTrace: stackTrace,
              reason: 'RevenueCat sign-out failed',
            );
          }
        },
      );
    }
  }

  /// Serializes customer switches and billing operations on the SDK's shared instance
  Future<T> enqueue<T>(Future<T> Function() operation) {
    final result = accountQueue.then(
      (_) => operation(),
    );

    accountQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );

    return result;
  }

  /// Runs an SDK operation for the captured account and discards results after an account change
  Future<T> forCurrentAccount<T>(
    Future<T> Function() operation, {
    void Function(T)? onResult,
  }) {
    final uid = auth.currentUser?.uid;
    final revision = accountRevision;

    return enqueue(
      () async {
        ensureAvailable();
        if (uid == null || uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        if (await Purchases.appUserID != uid) {
          await Purchases.logIn(uid);
        }

        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        final result = await operation();

        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        onResult?.call(result);

        return result;
      },
    );
  }

  /// Loads entitlement status and exposes a retryable state if RevenueCat cannot be reached
  Future<SubscriptionStatus> refreshStatus() async {
    if (!isAvailable || auth.currentUser == null) {
      return SubscriptionStatus.unavailable;
    }

    final revision = accountRevision;
    try {
      await hasPremiumAccess();
    } catch (error, stackTrace) {
      if (revision == accountRevision) {
        value = SubscriptionStatus.unavailable;
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'RevenueCat status refresh failed',
        );
      }
    }
    return value;
  }

  /// Checks Premium access and publishes the current account's result
  Future<bool> hasPremiumAccess() => forCurrentAccount(Purchases.getCustomerInfo, onResult: updateStatus).then(hasPremiumEntitlement);

  /// Publishes the entitlement state returned by a successful SDK operation
  void updateStatus(CustomerInfo customerInfo) => value = hasPremiumEntitlement(customerInfo) ? SubscriptionStatus.premium : SubscriptionStatus.free;

  /// Checks whether `RevenueCat` reports the app's `Premium` entitlement as active
  bool hasPremiumEntitlement(CustomerInfo customerInfo) {
    final entitlement = customerInfo.entitlements.active[premiumEntitlementId];
    return entitlement != null && (kDebugMode || !entitlement.isSandbox);
  }

  /// Prevents billing calls when RevenueCat has not been initialized
  void ensureAvailable() {
    if (!isAvailable) {
      throw StateError('Subscriptions are unavailable');
    }
  }

  /// Loads packages from the current offering, including their localized prices
  Future<List<Package>> getAvailablePackages() async {
    final offerings = await forCurrentAccount(Purchases.getOfferings);
    return offerings.current?.availablePackages ?? const <Package>[];
  }

  /// Opens checkout and reports Premium access, cancellation, or a pending payment
  Future<SubscriptionPurchaseResult> purchasePackage(Package package) async {
    try {
      final result = await forCurrentAccount(
        () => Purchases.purchase(PurchaseParams.package(package)),
        onResult: (result) => updateStatus(result.customerInfo),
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
  Future<bool> restorePurchases() => forCurrentAccount(Purchases.restorePurchases, onResult: updateStatus).then(hasPremiumEntitlement);
}
