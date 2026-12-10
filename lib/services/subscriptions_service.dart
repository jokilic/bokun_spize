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

  /// Configures [RevenueCat] on `iOS` or `Android` and starts observing [Firebase] sign-in and app resume
  Future<void> init() async {
    /// Platform is not `iOS` or `Android`, don't do anything
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      logSubscription('SDK setup skipped on an unsupported platform');
      return;
    }

    // Use the Test Store as a debug fallback and require a platform key in profile and release builds
    final platformApiKey = defaultTargetPlatform == TargetPlatform.iOS ? iosApiKey : androidApiKey;
    final apiKey = kDebugMode && platformApiKey.isEmpty ? testStoreApiKey : platformApiKey;

    /// Error with `apiKey`, don't do anything
    if (apiKey.isEmpty || (!kDebugMode && apiKey.startsWith('test_'))) {
      logSubscription('SDK setup skipped because the build has no usable SDK key');
      return;
    }

    final store = apiKey.startsWith('test_') ? 'Test Store' : (defaultTargetPlatform == TargetPlatform.iOS ? 'App Store' : 'Google Play');
    logSubscription('Configuring $store');

    final revision = accountRevision;
    try {
      await Purchases.configure(
        PurchasesConfiguration(apiKey)..appUserID = auth.currentUser?.uid,
      );

      if (revision != accountRevision) {
        return;
      }

      isAvailable = true;

      /// Publish the current account before releasing calls waiting for setup
      WidgetsBinding.instance.addObserver(this);
      var isInitialAuthEvent = true;
      authSubscription = auth.authStateChanges().listen(
        (user) {
          final alreadyHandled = isInitialAuthEvent && user?.uid == activeUid;
          isInitialAuthEvent = false;
          if (!alreadyHandled) {
            handleAccountChanged(user);
          }
        },
      );
      handleAccountChanged(auth.currentUser);
      logSubscription('SDK ready. Watching Firebase sign-in and sign-out');
    } catch (error, stackTrace) {
      logSubscription('SDK setup failed', error: error);
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'RevenueCat initialization failed',
      );
    }
  }

  /// Rechecks subscription access when the app returns to the foreground, including after a trip to the store
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && activeUid != null) {
      logSubscription('App resumed. Refreshing subscription access');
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

  /// Allows startup to continue while billing calls share the same SDK setup
  late final Future<void> initialization = init();

  /// Public RevenueCat SDK keys for App Store and Google Play builds
  static const iosApiKey = '';
  static const androidApiKey = '';

  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';

  /// RevenueCat lookup key shared with the backend
  final subscriptionEntitlementId = 'plus';

  /// Indicates whether the [RevenueCat] SDK was configured successfully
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

  /// Writes debug billing diagnostics using fixed messages and safe error metadata
  // TODO: Remove this when finished
  void logSubscription(String message, {Object? error}) {
    if (kDebugMode) {
      final errorCode = error is PlatformException ? int.tryParse(error.code) : null;
      final errorDetails = error == null ? '' : ' (${error.runtimeType}${errorCode == null ? '' : ', code $errorCode'})';
      debugPrint('[SUBS] $message$errorDetails');
    }
  }

  /// Clears the previous account's status immediately and schedules a refresh or SDK sign-out
  void handleAccountChanged(User? user) {
    final uid = user?.uid;
    activeUid = uid;
    final revision = ++accountRevision;
    value = uid == null ? SubscriptionStatus.unavailable : SubscriptionStatus.unknown;
    logSubscription('Firebase auth changed. Signed in: ${uid != null}. Status: ${value.name}');

    if (uid != null) {
      refreshStatus();
    } else {
      enqueue(
        () async {
          try {
            // Log out an identified SDK customer only while this sign-out is still current
            if (revision == accountRevision && auth.currentUser == null && !(await Purchases.isAnonymous)) {
              await Purchases.logOut();
              logSubscription('Signed out of RevenueCat');
            }
          } catch (error, stackTrace) {
            logSubscription('RevenueCat sign-out failed', error: error);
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

  /// Refreshes shared access and returns unavailable if the current account's check fails
  Future<SubscriptionStatus> refreshStatus() async {
    if (!isAvailable || auth.currentUser == null) {
      logSubscription('Status check skipped because billing or sign-in is unavailable');
      return SubscriptionStatus.unavailable;
    }

    final revision = accountRevision;
    try {
      await hasSubscriptionAccess();
    } catch (error, stackTrace) {
      if (revision == accountRevision) {
        value = SubscriptionStatus.unavailable;
        logSubscription('Status refresh failed. Status: ${value.name}', error: error);
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'RevenueCat status refresh failed',
        );
      }
    }
    return value;
  }

  /// Reads the latest customer info available to the SDK and publishes subscription access
  Future<bool> hasSubscriptionAccess() async {
    logSubscription('Checking subscription access');
    final customerInfo = await forCurrentAccount(Purchases.getCustomerInfo, onResult: updateStatus);
    return hasSubscriptionEntitlement(customerInfo);
  }

  /// Restores purchases from the current store account and publishes the resulting subscription status
  Future<bool> restorePurchases() async {
    logSubscription('Restoring purchases');
    try {
      final customerInfo = await forCurrentAccount(Purchases.restorePurchases, onResult: updateStatus);
      final hasAccess = hasSubscriptionEntitlement(customerInfo);
      logSubscription('Restore completed. Subscription active: $hasAccess');
      return hasAccess;
    } catch (error) {
      logSubscription('Restore failed', error: error);
      rethrow;
    }
  }

  /// Updates listeners with the entitlement returned by a successful check, purchase, or restore
  void updateStatus(CustomerInfo customerInfo) {
    value = hasSubscriptionEntitlement(customerInfo) ? SubscriptionStatus.subscribed : SubscriptionStatus.free;
    final sandbox = customerInfo.entitlements.active[subscriptionEntitlementId]?.isSandbox;
    logSubscription(
      'Subscription status: ${value.name}. Active sandbox entitlement: ${sandbox == true}',
    );
  }

  /// Checks the active subscription entitlement and accepts sandbox access only in debug builds
  bool hasSubscriptionEntitlement(CustomerInfo customerInfo) {
    final entitlement = customerInfo.entitlements.active[subscriptionEntitlementId];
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
    logSubscription('Loading subscription packages');
    try {
      final offerings = await forCurrentAccount(Purchases.getOfferings);
      final packages = offerings.current?.availablePackages ?? const <Package>[];
      logSubscription('Current offering: ${offerings.current?.identifier ?? 'none'}. Packages: ${packages.length}');
      return packages;
    } catch (error) {
      logSubscription('Loading subscription packages failed', error: error);
      rethrow;
    }
  }

  /// Opens checkout, updates access from the result, and forwards unexpected SDK errors to the caller
  Future<SubscriptionPurchaseResult> purchasePackage(Package package) async {
    logSubscription('Opening checkout for package ${package.identifier}');
    try {
      final result = await forCurrentAccount(
        () => Purchases.purchase(
          PurchaseParams.package(package),
        ),
        onResult: (result) => updateStatus(
          result.customerInfo,
        ),
      );

      final outcome = hasSubscriptionEntitlement(result.customerInfo) ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive;
      logSubscription('Checkout completed. Result: ${outcome.name}');
      return outcome;
    } on PlatformException catch (error) {
      final errorCode = PurchasesErrorHelper.getErrorCode(error);
      switch (errorCode) {
        case PurchasesErrorCode.purchaseCancelledError:
          logSubscription('Checkout cancelled');
          return SubscriptionPurchaseResult.cancelled;
        case PurchasesErrorCode.paymentPendingError:
          logSubscription('Checkout payment pending');
          return SubscriptionPurchaseResult.pending;
        default:
          logSubscription('Checkout failed: ${errorCode.name}', error: error);
          rethrow;
      }
    } catch (error) {
      logSubscription('Checkout failed', error: error);
      rethrow;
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
  }) async {
    final uid = auth.currentUser?.uid;
    if (!isAvailable) {
      await initialization;
    }
    final revision = accountRevision;

    return enqueue(
      () async {
        ensureAvailable();
        if (uid == null || uid != auth.currentUser?.uid || revision != accountRevision) {
          logSubscription('SDK operation skipped because the Firebase session changed or ended');
          throw StateError('The signed-in account changed');
        }

        if (await Purchases.appUserID != uid) {
          logSubscription('Linking RevenueCat to the signed-in Firebase account');
          await Purchases.logIn(uid);
          logSubscription('RevenueCat account linked');
        }

        // Firebase can change while the RevenueCat login or store operation is in flight
        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          logSubscription('SDK operation skipped after an account change during identification');
          throw StateError('The signed-in account changed');
        }

        final result = await operation();

        if (uid != auth.currentUser?.uid || revision != accountRevision) {
          logSubscription('SDK result discarded because the Firebase session changed');
          throw StateError('The signed-in account changed');
        }

        onResult?.call(result);

        return result;
      },
    );
  }
}
