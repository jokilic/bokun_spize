import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get_it/get_it.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../constants/constants.dart';
import '../models/plus_offer.dart';
import '../models/plus_subscription.dart';
import '../util/crashlytics.dart';
import '../util/null_state.dart';
import '../util/tracking.dart';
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
         plus: null,
         offer: null,
         remainingFreeAICalls: null,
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

    /// Use the `Test Store` in `debug` and the `native store` in `profile` & `release`
    final platformApiKey = defaultTargetPlatform == TargetPlatform.iOS ? iosApiKey : androidApiKey;
    final apiKey = kDebugMode ? testStoreApiKey : platformApiKey;

    /// Reject empty keys and prevent `Test Store` use outside `debug` builds
    if (apiKey.isEmpty || (!kDebugMode && apiKey.startsWith('test_'))) {
      reportHandledError(
        error: StateError('Invalid billing configuration'),
        stackTrace: StackTrace.current,
        reason: 'billing_configuration',
      );
      return;
    }

    try {
      /// Configure `RevenueCat` with proper `appUserID`
      await Purchases.configure(
        PurchasesConfiguration(apiKey)..appUserID = auth.currentUser?.uid,
      );

      /// Listener which gets triggered on any user info update
      if (!isDisposed) {
        Purchases.addCustomerInfoUpdateListener(
          handleCustomerInfoUpdate,
        );

        isAvailable = true;
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'RevenueCat initialization failed',
      );
    }
  }

  /// Bypass the customer info cache only on the first resume after opening subscription management
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && activeUid != null) {
      final forceRefresh = refreshAfterManagement;
      refreshAfterManagement = false;

      refreshStatus(
        forceRefresh: forceRefresh,
      );
    }
  }

  ///
  /// DISPOSE
  ///

  /// Stops observing app and auth changes and invalidates any outstanding account work
  @override
  Future<void> onDispose() async {
    WidgetsBinding.instance.removeObserver(this);

    if (isAvailable) {
      Purchases.removeCustomerInfoUpdateListener(handleCustomerInfoUpdate);
    }

    isAvailable = false;
    activeUid = null;
    accountRevision++;

    updateState(
      status: SubscriptionStatus.unavailable,
      remainingFreeAICalls: null,
    );

    isDisposed = true;
    await authSubscription?.cancel();
    await allowanceSubscription?.cancel();

    super.dispose();
  }

  ///
  /// VARIABLES
  ///

  /// Allows startup to continue while billing calls share the same SDK setup
  late final Future<void> initialization = init();

  /// Indicates whether the `RevenueCat` SDK was configured successfully
  var isAvailable = false;
  var isBillingInitializing = true;
  var isDisposed = false;

  /// Invalidates work across sign-out and sign-in, including a return to the same UID
  var accountRevision = 0;

  /// Keep the pending store return independent of the paywall's lifetime
  var refreshAfterManagement = false;

  /// Share a pending store lookup between startup and any open paywall
  Future<PlusOffer?>? offerRequest;

  /// Recheck access at the end of the current billing period
  Timer? expirationTimer;

  /// Stored active user UID
  String? activeUid;

  /// Listeners for auth & AI allowance
  StreamSubscription<User?>? authSubscription;
  StreamSubscription<int?>? allowanceSubscription;

  /// Completes when all previously queued SDK operations have finished
  Future<void> accountQueue = Future<void>.value();

  ///
  /// GETTERS
  ///

  /// Hide stale billing details while Firebase account changes are being delivered
  SubscriptionStatus get currentStatus => !isDisposed && activeUid != null && activeUid == auth.currentUser?.uid ? value.status : SubscriptionStatus.unavailable;

  /// Expose the offer only while it belongs to the current free account
  PlusOffer? get currentOffer => currentStatus == SubscriptionStatus.free ? value.offer : null;

  /// Show discount promotions only after the store confirms eligibility
  bool get hasDiscount => currentOffer?.discount != null;

  /// Return `bool` depending on user having AI meal access
  bool? get aiMealAccess {
    if (isDisposed || activeUid == null || activeUid != auth.currentUser?.uid) {
      return null;
    }

    final remaining = value.remainingFreeAICalls;

    if (value.status == SubscriptionStatus.subscribed || (remaining != null && remaining > 0)) {
      return true;
    }

    return value.status == SubscriptionStatus.free && remaining == 0 ? false : null;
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
    refreshAfterManagement = false;

    /// Increment account revision
    final revision = ++accountRevision;

    /// Dispose subscriptions
    allowanceSubscription?.cancel();
    allowanceSubscription = null;

    /// Update `state` to initial
    updateState(
      status: uid != null && (isAvailable || isBillingInitializing) ? SubscriptionStatus.unknown : SubscriptionStatus.unavailable,
      remainingFreeAICalls: null,
    );

    /// User exists, trigger new listener
    if (uid != null) {
      allowanceSubscription = firebase.listenToAIMealAllowance().listen(
        (allowance) {
          if (revision == accountRevision && uid == auth.currentUser?.uid) {
            updateState(
              remainingFreeAICalls: allowance,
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

  /// Refresh shared access without discarding a verified, unexpired billing period
  Future<SubscriptionStatus> refreshStatus({
    bool forceRefresh = false,
  }) async {
    /// Subscriptions not available or no user, update `status`
    if (!isAvailable || auth.currentUser == null) {
      return SubscriptionStatus.unavailable;
    }

    final revision = accountRevision;

    /// Update user subscription access
    try {
      await checkSubscription(
        () async {
          if (forceRefresh) {
            await Purchases.invalidateCustomerInfoCache();
          }

          return Purchases.getCustomerInfo();
        },
      );
    } catch (error, stackTrace) {
      if (revision == accountRevision) {
        /// A failed store lookup cannot confirm cancellation or extend access past expiry
        final expires = value.plus?.expirationDate;
        if (currentStatus != SubscriptionStatus.subscribed || expires == null || !expires.isAfter(DateTime.now())) {
          updateState(
            status: SubscriptionStatus.unavailable,
          );
        }

        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'RevenueCat status refresh failed',
        );
      }
    }

    return value.status;
  }

  /// Re-read through the account queue because callbacks can belong to a previous customer
  void handleCustomerInfoUpdate(CustomerInfo customerInfo) {
    if (!isDisposed && isAvailable && activeUid != null && activeUid == auth.currentUser?.uid) {
      unawaited(refreshStatus());
    }
  }

  /// Restore purchases independently of the current offering
  Future<bool> restorePurchases() => checkSubscription(Purchases.restorePurchases);

  /// Publish access only after the SDK operation and tester lookup finish for the same account
  Future<bool> checkSubscription(Future<CustomerInfo> Function() operation) async {
    final plus = await forCurrentAccount<PlusSubscription?>(
      () async {
        final uid = auth.currentUser!.uid;
        final customerInfo = await operation();
        final entitlement = customerInfo.entitlements.active['plus'];

        /// Match Firebase's sandbox access policy even when using the `Test Store`
        if (entitlement == null || (entitlement.isSandbox && !await firebase.isSubscriptionTester(uid))) {
          return null;
        }

        return PlusSubscription(
          willRenew: entitlement.willRenew,
          expirationDate: entitlement.expirationDate,
          store: entitlement.store,
          managementUrl: customerInfo.managementURL,
        );
      },
      onResult: (subscription) => updateState(
        status: subscription == null ? SubscriptionStatus.free : SubscriptionStatus.subscribed,
        plus: subscription,
      ),
    );

    return plus != null;
  }

  /// Refresh the shared offer while allowing the paywall to join an active preload
  Future<PlusOffer?> getAvailableOffer() async {
    if (currentStatus != SubscriptionStatus.free) {
      return null;
    }

    final pending = offerRequest;
    if (pending != null) {
      return pending;
    }

    final request = fetchAvailableOffer();
    offerRequest = request;

    try {
      final offer = await request;
      if (request != offerRequest || currentStatus != SubscriptionStatus.free) {
        return null;
      }

      /// Clear the previous price if the monthly package is no longer available
      updateState(
        offer: offer,
      );
      return offer;
    } finally {
      if (request == offerRequest) {
        offerRequest = null;
      }
    }
  }

  /// Keep the offering and eligibility check within the same account session
  Future<PlusOffer?> fetchAvailableOffer() => forCurrentAccount(
    () async {
      final offering = (await Purchases.getOfferings()).current;

      final package = offering?.monthly;
      if (offering == null || package == null) {
        return null;
      }

      final product = package.storeProduct;
      var eligible = false;

      if (defaultTargetPlatform == TargetPlatform.iOS && product.introductoryPrice != null) {
        try {
          final results = await Purchases.checkTrialOrIntroductoryPriceEligibility(
            [product.identifier],
          );

          eligible = results[product.identifier]?.status == IntroEligibilityStatus.introEligibilityStatusEligible;
        } on PlatformException catch (error, stackTrace) {
          reportHandledError(
            error: error,
            stackTrace: stackTrace,
            reason: 'intro_offer_eligibility',
          );

          /// Keep regular checkout available if Apple eligibility cannot be confirmed
        }
      }

      return PlusOffer.fromOffering(
        offering: offering,
        package: package,
        appleEligible: eligible,
      );
    },
  );

  /// Open checkout, update access from the result, and forward unexpected SDK errors to the caller
  Future<SubscriptionPurchaseResult> purchasePackage(PlusOffer offer) async {
    try {
      final hasAccess = await checkSubscription(
        () async {
          /// An earlier queued refresh may have activated Plus since the tap
          if (currentStatus != SubscriptionStatus.free) {
            throw StateError('Checkout requires a free account');
          }

          final result = await Purchases.purchase(
            offer.purchaseParams,
          );

          return result.customerInfo;
        },
      );

      return hasAccess ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive;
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

  /// Updates `state`
  void updateState({
    SubscriptionStatus? status,
    PlusSubscription? plus,
    Object? offer = nullStateNoChange,
    Object? remainingFreeAICalls = nullStateNoChange,
  }) {
    if (isDisposed) {
      return;
    }

    /// Include deferred access changes without counting refreshes as new purchases
    if (activeUid != null && status != null && status != value.status && status != SubscriptionStatus.unknown) {
      track(
        AnalyticsEvent.subscriptionStatusChanged,
        parameters: {
          'status': status.name,
        },
      );
      if (status == SubscriptionStatus.unavailable) {
        track(
          AnalyticsEvent.subscriptionCheckUnavailable,
          parameters: {
            'source': 'billing',
          },
        );
      }
    }

    /// Only entitlement updates replace the billing details and expiry timer
    if (status != null) {
      expirationTimer?.cancel();
      final remaining = plus?.expirationDate?.difference(DateTime.now());
      if (remaining != null && remaining > Duration.zero) {
        expirationTimer = Timer(remaining, () => refreshStatus(forceRefresh: true));
      }
    }

    final nextStatus = status ?? value.status;
    final enteredFree = nextStatus == SubscriptionStatus.free && value.status != SubscriptionStatus.free;
    if (nextStatus != SubscriptionStatus.free) {
      offerRequest = null;
    }

    final nextOffer = identical(offer, nullStateNoChange) ? value.offer : offer as PlusOffer?;
    value = (
      offer: nextStatus == SubscriptionStatus.free ? nextOffer : null,
      plus: status == null ? value.plus : plus,
      status: nextStatus,
      remainingFreeAICalls: identical(remainingFreeAICalls, nullStateNoChange) ? value.remainingFreeAICalls : remainingFreeAICalls as int?,
    );

    /// Preload without blocking startup or billing access, the paywall retries and reports failures
    if (enteredFree) {
      getAvailableOffer().ignore();
    }
  }
}
