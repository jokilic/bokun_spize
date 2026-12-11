import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../constants/durations.dart';
import '../util/crashlytics.dart';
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

typedef SubscriptionsState = ({SubscriptionStatus status, AIMealAllowance? aiMealAllowance});

class SubscriptionsService extends ValueNotifier<SubscriptionsState> with WidgetsBindingObserver implements Disposable {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseService firebase;
  FirebaseAuth get auth => firebase.auth;

  SubscriptionsService({
    required this.firebase,
  }) : super((
         status: SubscriptionStatus.unavailable,
         aiMealAllowance: null,
       ));

  ///
  /// INIT
  ///

  /// Starts observing allowance changes before configuring RevenueCat
  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);

    handleAccountChanged(auth.currentUser);

    authSubscription = auth.authStateChanges().listen(
      (user) {
        if (user?.uid != activeUid) {
          handleAccountChanged(user);
        }
      },
    );

    await configureBilling();
    isBillingInitializing = false;

    if (!isDisposed) {
      syncBillingAccount();
    }
  }

  /// Configures RevenueCat on supported platforms with a usable SDK key
  Future<void> configureBilling() async {
    /// Platform is not `iOS` or `Android`, don't do anything
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.iOS && defaultTargetPlatform != TargetPlatform.android)) {
      return;
    }

    // Use the Test Store as a debug fallback and require a platform key in profile and release builds
    final platformApiKey = defaultTargetPlatform == TargetPlatform.iOS ? iosApiKey : androidApiKey;
    final apiKey = kDebugMode && platformApiKey.isEmpty ? testStoreApiKey : platformApiKey;

    /// Error with `apiKey`, don't do anything
    if (apiKey.isEmpty || (!kDebugMode && apiKey.startsWith('test_'))) {
      return;
    }

    final store = apiKey.startsWith('test_') ? 'Test Store' : (defaultTargetPlatform == TargetPlatform.iOS ? 'App Store' : 'Google Play');

    try {
      await Purchases.configure(
        PurchasesConfiguration(apiKey)..appUserID = auth.currentUser?.uid,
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

  /// Rechecks subscription access when the app returns to the foreground, including after a trip to the store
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

    value = (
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

  /// Public RevenueCat SDK keys for App Store and Google Play builds
  static const iosApiKey = '';
  static const androidApiKey = '';

  final testStoreApiKey = 'test_lAHsFILRJddvqyQhucEWlCWatGV';

  /// RevenueCat lookup key shared with the backend
  final subscriptionEntitlementId = 'plus';

  /// Indicates whether the [RevenueCat] SDK was configured successfully
  var isAvailable = false;
  var isBillingInitializing = true;
  var isDisposed = false;

  /// Invalidates work across sign-out and sign-in, including a return to the same UID
  var accountRevision = 0;

  String? activeUid;
  StreamSubscription<User?>? authSubscription;
  StreamSubscription<AIMealAllowance?>? allowanceSubscription;

  /// Completes when all previously queued SDK operations have finished
  Future<void> accountQueue = Future<void>.value();

  ///
  /// GETTERS
  ///

  /// Resolves access as soon as the shared state can prove eligibility or exhaustion
  bool? get aiMealAccess {
    final allowance = value.aiMealAllowance;
    final remaining = allowance?.remainingFreeAICalls;

    if (value.status == SubscriptionStatus.subscribed || allowance?.weeklyLimitEnabled == false || (remaining != null && remaining > 0)) {
      return true;
    }

    return value.status == SubscriptionStatus.free && remaining == 0 ? false : null;
  }

  ///
  /// METHODS
  ///

  /// Clears the previous account's state and starts a fresh allowance subscription
  void handleAccountChanged(User? user) {
    final uid = user?.uid;
    activeUid = uid;
    final revision = ++accountRevision;
    allowanceSubscription?.cancel();
    allowanceSubscription = null;
    value = (
      status: uid != null && (isAvailable || isBillingInitializing) ? SubscriptionStatus.unknown : SubscriptionStatus.unavailable,
      aiMealAllowance: null,
    );

    if (uid != null) {
      allowanceSubscription = firebase.listenToAIMealAllowance().listen(
        (allowance) {
          if (revision == accountRevision && uid == auth.currentUser?.uid) {
            value = (
              status: value.status,
              aiMealAllowance: allowance,
            );
          }
        },
      );
    }

    if (!isBillingInitializing) {
      syncBillingAccount();
    }
  }

  /// Refreshes the current entitlement or signs out the previous RevenueCat customer
  void syncBillingAccount() {
    if (!isAvailable) {
      setSubscriptionStatus(
        SubscriptionStatus.unavailable,
      );
      return;
    }

    final revision = accountRevision;
    if (activeUid != null) {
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

  /// Refreshes shared access and returns unavailable if the current account's check fails
  Future<SubscriptionStatus> refreshStatus() async {
    if (!isAvailable || auth.currentUser == null) {
      return SubscriptionStatus.unavailable;
    }

    final revision = accountRevision;
    try {
      await hasSubscriptionAccess();
    } catch (error, stackTrace) {
      if (revision == accountRevision) {
        setSubscriptionStatus(SubscriptionStatus.unavailable);
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'RevenueCat status refresh failed',
        );
      }
    }
    return value.status;
  }

  /// Publishes an entitlement result while retaining the current allowance
  void setSubscriptionStatus(SubscriptionStatus status) => value = (
    status: status,
    aiMealAllowance: value.aiMealAllowance,
  );

  /// Waits for current access and asks Firebase directly if the shared checks stay unresolved
  Future<bool> waitForAIMealAccess() async {
    final uid = auth.currentUser?.uid;
    final revision = accountRevision;

    /// Validates that a pending result still belongs to the account that started it
    bool isCurrentAccount() => !isDisposed && uid != null && uid == auth.currentUser?.uid && uid == activeUid && revision == accountRevision;

    if (!isCurrentAccount()) {
      throw StateError('The signed-in account changed');
    }

    final result = Completer<void>();

    /// Wakes the submit action once access resolves or the account changes
    void handleChange() {
      final needsBackendCheck = value.status == SubscriptionStatus.unavailable && value.aiMealAllowance?.remainingFreeAICalls == 0;
      if (!result.isCompleted && (!isCurrentAccount() || aiMealAccess != null || needsBackendCheck)) {
        result.complete();
      }
    }

    addListener(handleChange);
    try {
      handleChange();
      await result.future.timeout(BokunSpizeDurations.firebaseTimeout, onTimeout: result.complete);
    } finally {
      removeListener(handleChange);
    }

    if (!isCurrentAccount()) {
      throw StateError('The signed-in account changed');
    }

    final allowed =
        aiMealAccess ??
        await firebase.checkAIMealAccess().timeout(
          BokunSpizeDurations.firebaseTimeout,
        );

    if (!isCurrentAccount()) {
      throw StateError('The signed-in account changed');
    }
    return allowed;
  }

  /// Reads the latest customer info available to the SDK and publishes subscription access
  Future<bool> hasSubscriptionAccess() async {
    final customerInfo = await forCurrentAccount(Purchases.getCustomerInfo, onResult: updateStatus);
    return hasSubscriptionEntitlement(customerInfo);
  }

  /// Restores purchases from the current store account and publishes the resulting subscription status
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

  /// Updates listeners with the entitlement returned by a successful check, purchase, or restore
  void updateStatus(CustomerInfo customerInfo) => setSubscriptionStatus(
    hasSubscriptionEntitlement(customerInfo) ? SubscriptionStatus.subscribed : SubscriptionStatus.free,
  );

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
    try {
      final offerings = await forCurrentAccount(Purchases.getOfferings);
      final packages = offerings.current?.availablePackages ?? const <Package>[];
      return packages;
    } catch (error) {
      rethrow;
    }
  }

  /// Opens checkout, updates access from the result, and forwards unexpected SDK errors to the caller
  Future<SubscriptionPurchaseResult> purchasePackage(Package package) async {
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

      return outcome;
    } on PlatformException catch (error) {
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
}
