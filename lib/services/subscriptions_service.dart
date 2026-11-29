import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../util/crashlytics.dart';

/// Checkout outcomes the paywall can handle directly
enum SubscriptionPurchaseResult {
  /// The returned customer info includes an active Premium entitlement
  premiumActive,

  /// Checkout completed and the returned customer info shows no Premium access
  premiumInactive,

  /// The user closed checkout without completing the purchase
  cancelled,

  /// The store is still processing the payment
  pending,
}

/// Shared Premium access state for the signed-in account
enum SubscriptionStatus {
  /// Waiting for the first entitlement check after an account change
  unknown,

  /// The account's customer info shows no active Premium entitlement
  free,

  /// The account's customer info shows an active Premium entitlement
  premium,

  /// Access cannot be determined because billing is unavailable, the user signed out, or a refresh failed
  unavailable,
}

/// Keeps RevenueCat tied to the Firebase account and publishes Premium status to the app
class SubscriptionsService extends ValueNotifier<SubscriptionStatus> with WidgetsBindingObserver implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseAuth auth;

  /// Starts with billing unavailable until the SDK is configured and the account is checked
  SubscriptionsService({
    required this.auth,
  }) : super(SubscriptionStatus.unavailable);

  ///
  /// INIT
  ///

  /// Configures RevenueCat on iOS or Android and starts observing Firebase sign-in and app resume
  Future<void> init() async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    // Use the Test Store as a debug fallback and require a platform key in profile and release builds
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

  /// Rechecks Premium when the app returns to the foreground, including after a trip to the store
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && activeUid != null) {
      refreshStatus();
    }
  }

  ///
  /// DISPOSE
  ///

  /// Stops observing app and auth changes and invalidates any outstanding account work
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

  /// Enables the Flutter AI meal gate, with a matching flag configured for Cloud Functions
  static const aiMealPremiumRequired = bool.fromEnvironment('AI_MEAL_PREMIUM_REQUIRED');
  static const iosApiKey = String.fromEnvironment('REVENUECAT_IOS_API_KEY');
  static const androidApiKey = String.fromEnvironment('REVENUECAT_ANDROID_API_KEY');

  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';
  final premiumEntitlementId = 'premium';

  /// Indicates whether the RevenueCat SDK was configured successfully
  var isAvailable = false;

  /// Invalidates work across sign-out and sign-in, including a return to the same UID
  var accountRevision = 0;

  String? activeUid;
  StreamSubscription<User?>? authSubscription;

  /// Completes when all previously queued SDK operations have finished
  Future<void> accountQueue = Future<void>.value();

  ///
  /// METHODS
  ///

  /// Clears the previous account's status immediately and schedules a refresh or SDK sign-out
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
            // Log out an identified SDK customer only while this sign-out is still current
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

  /// Runs SDK calls one at a time so the customer stays fixed during checkout or restore
  Future<T> enqueue<T>(Future<T> Function() operation) {
    final result = accountQueue.then(
      (_) => operation(),
    );

    // Keep the queue moving after a failure while returning the original error to its caller
    accountQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );

    return result;
  }

  /// Pins an SDK operation to the Firebase UID and publishes its result only for the same session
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

        // Firebase can change while the RevenueCat login or store operation is in flight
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

  /// Refreshes shared access and returns unavailable if the current account's check fails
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

  /// Reads the latest customer info available to the SDK and publishes Premium access
  Future<bool> hasPremiumAccess() => forCurrentAccount(Purchases.getCustomerInfo, onResult: updateStatus).then(hasPremiumEntitlement);

  /// Updates listeners with the entitlement returned by a successful check, purchase, or restore
  void updateStatus(CustomerInfo customerInfo) => value = hasPremiumEntitlement(customerInfo) ? SubscriptionStatus.premium : SubscriptionStatus.free;

  /// Checks the active Premium entitlement and accepts sandbox access only in debug builds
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

  /// Loads the current offering's packages and localized prices, with an empty list when no offering is available
  Future<List<Package>> getAvailablePackages() async {
    final offerings = await forCurrentAccount(Purchases.getOfferings);
    return offerings.current?.availablePackages ?? const <Package>[];
  }

  /// Opens checkout, updates access from the result, and forwards unexpected SDK errors to the caller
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

  /// Restores purchases from the current store account and publishes the resulting Premium status
  Future<bool> restorePurchases() => forCurrentAccount(Purchases.restorePurchases, onResult: updateStatus).then(hasPremiumEntitlement);
}
