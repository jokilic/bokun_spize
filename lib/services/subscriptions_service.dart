import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../util/crashlytics.dart';
import '../util/null_state.dart';
import '../util/typedefs.dart';
import 'firebase_service.dart';

/// Checkout outcomes the paywall can handle directly
enum SubscriptionPurchaseResult {
  /// The returned customer info includes an active subscription entitlement
  subscriptionActive,

  /// The returned customer info shows no subscription access
  subscriptionInactive,

  /// The user closed checkout without completing the purchase
  cancelled,

  /// The store is still processing the payment
  pending,
}

/// Shared subscription access state for the signed-in account
enum SubscriptionStatus {
  /// Waiting for the first entitlement check after an account change
  unknown,

  /// The account's customer info shows no active subscription entitlement
  free,

  /// The account's customer info shows an active subscription entitlement
  subscribed,

  /// Access cannot be determined because billing is unavailable, the user signed out, or a refresh failed
  unavailable,
}

class SubscriptionsService extends ValueNotifier<SubscriptionsState> with WidgetsBindingObserver implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseAuth auth;
  final FirebaseService firebase;

  SubscriptionsService({
    required this.auth,
    required this.firebase,
  }) : super((
         status: SubscriptionStatus.unavailable,
         aiMealAllowance: null,
       ));

  ///
  /// INIT
  ///

  /// Start observing allowance changes before configuring `RevenueCat`
  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);

    handleAccountChanged(
      user: auth.currentUser,
    );

    /// Start listening to user changes
    authSubscription = auth.authStateChanges().listen(
      (user) {
        if (user?.uid != activeUid) {
          handleAccountChanged(
            user: user,
          );
        }
      },
    );

    /// Initialize `RevenueCat`
    await configureBilling();
    isBillingInitializing = false;

    /// Subscriptions is active, refresh new user
    if (!isDisposed) {
      syncBillingAccount();
    }
  }

  /// Configures `RevenueCat` on supported platforms with a usable SDK key
  Future<void> configureBilling() async {
    /// Platform is not `iOS` or `Android`, don't do anything
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    /// Get API key, depending on the platform
    // final platformApiKey = defaultTargetPlatform == TargetPlatform.iOS ? iosApiKey : androidApiKey;

    /// Keep Test Store initialization and sandbox access in sync
    if (testStoreApiKey.isEmpty || (testStoreApiKey.startsWith('test_') && !allowSandboxAccess)) {
      return;
    }

    try {
      /// Configure `RevenueCat` with proper `appUserID`
      await Purchases.configure(
        PurchasesConfiguration(testStoreApiKey)..appUserID = auth.currentUser?.uid,
      );

      isAvailable = !isDisposed;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'RevenueCat initialization failed',
      );
    }
  }

  /// Recheck subscription access when the app returns to the foreground, including after going to the store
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

    isDisposed = true;
    isAvailable = false;
    accountRevision++;

    updateState(
      status: SubscriptionStatus.unavailable,
      aiMealAllowance: null,
    );

    await authSubscription?.cancel();
    await allowanceSubscription?.cancel();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  /// Allows startup to continue while billing calls share the same SDK setup
  late final Future<void> initialization = init();

  /// `RevenueCat` SDK keys for `Android` and `iOS` builds
  // TODO: Proper value here
  static const iosApiKey = '';
  static const androidApiKey = '';

  // TODO: Proper value here
  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';

  /// Indicates whether the `RevenueCat` SDK was configured successfully
  var isAvailable = false;
  var isBillingInitializing = true;

  /// TODO: Disable release testing before store distribution
  static const enableReleaseTestStore = true;
  var isDisposed = false;

  /// Invalidates work across sign-out and sign-in, including a return to the same UID
  var accountRevision = 0;

  /// Stored active user UID
  String? activeUid;

  /// Listeners for auth & AI allowance
  StreamSubscription<User?>? authSubscription;
  StreamSubscription<AIMealAllowance?>? allowanceSubscription;

  /// Completes when all previously queued SDK operations have finished
  Future<void> accountQueue = Future<void>.value();

  ///
  /// GETTERS
  ///

  /// Allow sandbox purchases in release only while testing with the Test Store key
  bool get allowSandboxAccess => kDebugMode || (kReleaseMode && enableReleaseTestStore && testStoreApiKey.startsWith('test_'));

  /// Return `bool` depending on user having AI meal access
  bool? get aiMealAccess {
    if (isDisposed || activeUid == null || activeUid != auth.currentUser?.uid) {
      return null;
    }

    final allowance = value.aiMealAllowance;
    final remaining = allowance?.remainingFreeAICalls;

    if (value.status == SubscriptionStatus.subscribed || allowance?.weeklyLimitEnabled == false || (remaining != null && remaining > 0)) {
      return true;
    }

    return value.status == SubscriptionStatus.free && (remaining ?? 0) <= 0 ? false : null;
  }

  ///
  /// METHODS
  ///

  /// Clears the previous account's `state` and starts a fresh allowance subscription
  void handleAccountChanged({
    required User? user,
  }) {
    /// Get new user UID
    final uid = user?.uid;
    activeUid = uid;

    /// Increment account revision
    final revision = ++accountRevision;

    /// Dispose subscriptions
    allowanceSubscription?.cancel();
    allowanceSubscription = null;

    /// Update `state` to initial
    updateState(
      status: uid != null && (isAvailable || isBillingInitializing) ? SubscriptionStatus.unknown : SubscriptionStatus.unavailable,
      aiMealAllowance: null,
    );

    /// User exists, trigger new listener
    if (uid != null) {
      allowanceSubscription = firebase.listenToAIMealAllowance().listen(
        (allowance) {
          if (revision == accountRevision && uid == auth.currentUser?.uid) {
            updateState(
              status: value.status,
              aiMealAllowance: allowance,
            );
          }
        },
      );
    }

    /// Billing is active, refresh new user
    if (!isBillingInitializing) {
      syncBillingAccount();
    }
  }

  /// Refresh the current entitlement or signs out the previous `RevenueCat` customer
  void syncBillingAccount() {
    /// Subscriptions not available, update `status`
    if (!isAvailable) {
      updateState(
        status: SubscriptionStatus.unavailable,
      );

      return;
    }

    final revision = accountRevision;

    /// User exists, refresh `status`
    if (activeUid != null) {
      refreshStatus();
    }
    /// User doesn't exist, log out from `RevenueCat`
    else {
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

  /// Refresh shared access and return unavailable if the current account's check fails
  Future<SubscriptionStatus> refreshStatus() async {
    /// Subscriptions not available or no user, update `status`
    if (!isAvailable || auth.currentUser == null) {
      return SubscriptionStatus.unavailable;
    }

    final revision = accountRevision;

    /// Update user subscription access
    try {
      await hasSubscriptionAccess();
    } catch (error, stackTrace) {
      if (revision == accountRevision) {
        updateState(
          status: SubscriptionStatus.unavailable,
        );

        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'RevenueCat status refresh failed',
        );
      }
    }

    return value.status;
  }

  /// Reads the latest customer info available to the SDK and publishes subscription access
  Future<bool> hasSubscriptionAccess() async {
    final customerInfo = await forCurrentAccount(
      Purchases.getCustomerInfo,
      onResult: updateStatus,
    );

    return hasSubscriptionEntitlement(customerInfo);
  }

  /// Restore purchases from the current store account and publishes the resulting subscription status
  Future<bool> restorePurchases() async {
    try {
      final customerInfo = await forCurrentAccount(
        Purchases.restorePurchases,
        onResult: updateStatus,
      );

      final hasAccess = hasSubscriptionEntitlement(customerInfo);

      return hasAccess;
    } catch (error) {
      rethrow;
    }
  }

  /// Check the active subscription entitlement against the current sandbox settings
  bool hasSubscriptionEntitlement(CustomerInfo customerInfo) {
    final entitlement = customerInfo.entitlements.active['plus'];
    return entitlement != null && (allowSandboxAccess || !entitlement.isSandbox);
  }

  /// Return the `Bite+` package when the current offering is available
  Future<Package?> getAvailablePackage() async {
    /// Fetch data from `RevenueCat`
    final offerings = await forCurrentAccount(
      Purchases.getOfferings,
    );

    /// Return first one
    return offerings.current?.availablePackages.firstOrNull;
  }

  /// Open checkout, update access from the result, and forward unexpected SDK errors to the caller
  Future<SubscriptionPurchaseResult> purchasePackage(Package package) async {
    try {
      /// Trigger purchase
      final result = await forCurrentAccount(
        () => Purchases.purchase(
          PurchaseParams.package(package),
        ),
        onResult: (result) => updateStatus(
          result.customerInfo,
        ),
      );

      /// Generate purchase `outcome`
      final outcome = hasSubscriptionEntitlement(result.customerInfo) ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive;

      return outcome;
    }
    /// Purchase error happened, return proper `enum`
    on PlatformException catch (error) {
      final errorCode = PurchasesErrorHelper.getErrorCode(error);

      switch (errorCode) {
        case PurchasesErrorCode.purchaseCancelledError:
          return SubscriptionPurchaseResult.cancelled;
        case PurchasesErrorCode.paymentPendingError:
          return SubscriptionPurchaseResult.pending;
        default:
          rethrow;
      }
    } catch (error) {
      rethrow;
    }
  }

  /// Run SDK calls one at a time so the customer stays fixed during checkout or restore
  Future<T> enqueue<T>(Future<T> Function() operation) {
    final result = accountQueue.then(
      (_) => operation(),
    );

    /// Keep the queue moving after a failure while returning the original error to its caller
    accountQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );

    return result;
  }

  /// Pin SDK operation to Firebase UID and publish its result only for the same session
  Future<T> forCurrentAccount<T>(
    Future<T> Function() operation, {
    void Function(T)? onResult,
  }) async {
    final uid = auth.currentUser?.uid;

    /// Not initialized, trigger it now
    if (!isAvailable) {
      await initialization;
    }

    final revision = accountRevision;

    return enqueue(
      () async {
        /// Not available, throw error
        if (isDisposed || !isAvailable) {
          throw StateError('Subscriptions are unavailable');
        }

        /// Account changed, throw error
        if (uid == null || uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        /// Wrong `uid`, trigger `RevenueCat` login
        if (await Purchases.appUserID != uid) {
          await Purchases.logIn(uid);
        }

        /// Firebase can change while `RevenueCat` login or store operation is in flight
        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        /// Trigger passed `operation`
        final result = await operation();

        /// Account changed, throw error
        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          throw StateError('The signed-in account changed');
        }

        /// Trigger passed `onResult`
        onResult?.call(result);

        return result;
      },
    );
  }

  /// Update listeners with the entitlement returned by a successful check, purchase, or restore
  void updateStatus(CustomerInfo customerInfo) => updateState(
    status: hasSubscriptionEntitlement(customerInfo) ? SubscriptionStatus.subscribed : SubscriptionStatus.free,
  );

  /// Updates `state`
  void updateState({
    SubscriptionStatus? status,
    Object? aiMealAllowance = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    value = (
      status: status ?? value.status,
      aiMealAllowance: identical(aiMealAllowance, nullStateNoChange) ? value.aiMealAllowance : aiMealAllowance as AIMealAllowance?,
    );
  }
}
