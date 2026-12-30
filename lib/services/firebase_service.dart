import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:uuid/uuid.dart';

import '../constants/durations.dart';
import '../models/account_deletion_request.dart';
import '../models/contact_message/contact_message.dart';
import '../models/localized_value.dart';
import '../models/meal/ai_meal_generation.dart';
import '../models/meal/ai_meal_quota_error.dart';
import '../models/meal/ai_meal_weekly_usage.dart';
import '../models/meal/meal.dart';
import '../models/meal/meal_image_metadata.dart';
import '../models/meal/meal_metadata.dart';
import '../models/notification/announcement.dart';
import '../models/notification/daily_summary.dart';
import '../models/notification/notification_settings.dart';
import '../models/notification/support_reply.dart';
import '../models/user_metrics/user_metrics.dart';
import '../models/weight_track/weight_track.dart';
import '../util/crashlytics.dart';
import '../util/meal_image.dart';
import '../util/meal_parse.dart';
import '../util/timezone.dart';
import '../util/tracking.dart';
import '../util/typedefs.dart';
import '../util/weight_track_parse.dart';
import 'cache_service.dart';
import 'remote_config_service.dart';

enum AuthProvider {
  google,
  apple,
  email,
  anonymous,
}

class FirebaseService {
  ///
  /// CONSTRUCTOR
  ///

  final FirebaseAuth auth;
  final FirebaseFirestore firestore;
  final FirebaseFunctions functions;
  final FirebaseStorage storage;
  final GoogleSignIn googleSignIn;
  final CacheService cache;
  final RemoteConfigService remoteConfig;
  Future<void> Function()? beforeSignOut;

  FirebaseService({
    required this.auth,
    required this.firestore,
    required this.functions,
    required this.storage,
    required this.googleSignIn,
    required this.cache,
    required this.remoteConfig,
    this.beforeSignOut,
  });

  ///
  /// INIT
  ///

  /// Starts loading meal cleanup for the first signed-in account after launch
  void init() => deleteAbandonedLoadingMeals();

  ///
  /// VARIABLES
  ///

  ///
  /// GETTERS
  ///

  String? get userUid => auth.currentUser?.uid;
  String? get userEmail => auth.currentUser?.email;
  String? get userPhoto => auth.currentUser?.photoURL;

  /// Returns the sign-in provider for the current user
  /// Possible values: 'google.com', 'apple.com', 'password', or null
  AuthProvider? get authProvider {
    final user = auth.currentUser;

    if (user == null) {
      return null;
    }

    for (final provider in user.providerData) {
      if (provider.providerId == 'google.com') {
        return AuthProvider.google;
      }
      if (provider.providerId == 'apple.com') {
        return AuthProvider.apple;
      }
    }

    if (user.isAnonymous) {
      return AuthProvider.anonymous;
    }

    if (user.providerData.any((provider) => provider.providerId == 'password')) {
      return AuthProvider.email;
    }

    return null;
  }

  ///
  /// METHODS
  ///

  /// Returns the current user's notification preferences document
  DocumentReference<Map<String, dynamic>>? get notificationSettingsDocument {
    final user = auth.currentUser;

    if (user == null) {
      return null;
    }

    return firestore.collection('users').doc(user.uid).collection('notificationSettings').doc('preferences');
  }

  /// Fetches `NotificationSettings` updates the current `locale` and `timezone` if different
  Future<NotificationSettings> getAndRefreshNotificationSettings({
    required Locale locale,
  }) async {
    try {
      /// Get current `NotificationSettings` from [Firebase]
      final storedSettings = await getNotificationSettings();
      final timezone = await getLocalTimezoneIdentifier(
        fallback: storedSettings?.timezone ?? defaultTimezone,
      );

      final settings =
          storedSettings ??
          NotificationSettings.defaults(
            timezone: timezone,
            locale: locale.languageCode,
          );
      final synchronizedSettings = settings.copyWith(
        timezone: timezone,
        locale: locale.languageCode,
      );

      /// Update new `NotificationSettings` in [Firebase]
      if (storedSettings == null || storedSettings.timezone != timezone || storedSettings.locale != locale.languageCode) {
        await writeNotificationSettings(
          settings: synchronizedSettings,
        );
      }

      return synchronizedSettings;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Refreshing notification settings failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Fetches notification settings for the current user
  Future<NotificationSettings?> getNotificationSettings() async {
    try {
      final document = notificationSettingsDocument;

      if (document == null) {
        return null;
      }

      final snapshot = await document.get();
      final data = snapshot.data();

      return data == null ? null : NotificationSettings.fromMap(data);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Getting notification settings failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Writes client-managed notification preferences while preserving scheduling metadata
  Future<bool> writeNotificationSettings({required NotificationSettings settings}) async {
    try {
      final document = notificationSettingsDocument;

      if (document == null) {
        return false;
      }

      await document.set(
        settings.toMap(),
        SetOptions(merge: true),
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Writing notification settings failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Adds a contact message to the root `contactMessages` collection in [Firebase]
  Future<bool> writeContactMessage({required ContactMessage contactMessage}) async {
    try {
      await firestore.collection('contactMessages').doc(contactMessage.id).set(
        {
          ...contactMessage.toMap(),
          'createdAt': FieldValue.serverTimestamp(),
        },
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Writing contact message failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Deletes a `contactMessage` from [Firebase]
  Future<bool> deleteContactMessage({required ContactMessage contactMessage}) async {
    try {
      await firestore
          .collection('contactMessages')
          .doc(
            contactMessage.id,
          )
          .delete();

      track(
        AnalyticsEvent.messageDeleted,
      );
      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting contact message failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Watches the latest contact messages, newest first
  /// Emits null on failure and an empty list when there are no messages
  Stream<List<ContactMessage>?> listenToContactMessages() async* {
    try {
      final query = firestore
          .collection('contactMessages')
          .orderBy(
            'createdAt',
            descending: true,
          )
          .limit(
            remoteConfig.value.latestEntriesLimit,
          );

      await for (final snapshot in query.snapshots()) {
        yield snapshot.docs.map((document) {
          final data = document.data();
          return ContactMessage.fromMap(data, id: document.id);
        }).toList();
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Listening to contact messages failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      yield null;
    }
  }

  /// Submits an admin reply and returns the saved text and push status
  Future<ContactReply?> replyToContactMessage(SupportReplyDraft draft) async {
    try {
      final response = await functions.httpsCallable('replyToContactMessage').call(draft.toMap());

      return parseContactReply(response.data);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Saving the support reply failed',
        filter: firebaseErrorFilter,
      );
      log(
        'Saving the support reply failed',
        error: error is FirebaseException ? error.code : error.runtimeType,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Publishes an announcement or retries its rejected pushes using the same ID
  Future<AnnouncementPublishResult> publishAnnouncement({
    required String id,
    LocalizedValue<AnnouncementTranslation>? announcement,
  }) async {
    try {
      final request = PublishAnnouncementRequest(announcementId: id, announcement: announcement);
      final response = await functions.httpsCallable('publishAnnouncement').call(request.toMap());
      return parseAnnouncementPublishResult(response.data);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Publishing announcement failed',
        filter: firebaseErrorFilter,
      );
      log('Publishing announcement failed', error: error, stackTrace: stackTrace);
      return AnnouncementPublishResult.publicationUnconfirmed;
    }
  }

  /// Deletes a published announcement by its Firestore document ID
  Future<bool> deleteAnnouncement({required Announcement announcement}) async {
    try {
      await firestore.collection('announcements').doc(announcement.id).delete();
      track(
        AnalyticsEvent.announcementDeleted,
      );
      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting announcement failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Selects the latest announcements for both admin and notification history views
  Query<Map<String, dynamic>> get announcementsQuery => firestore
      .collection('announcements')
      .orderBy(
        'sentAt',
        descending: true,
      )
      .limit(
        remoteConfig.value.latestEntriesLimit,
      );

  /// Maps published announcements using their Firestore document IDs
  List<Announcement> mapAnnouncements(QuerySnapshot<Map<String, dynamic>> snapshot) => snapshot.docs
      .map(
        (document) => Announcement.fromMap(
          document.data(),
          id: document.id,
        ),
      )
      .toList();

  /// Keeps the admin list in sync when announcements are deleted
  Stream<List<Announcement>> listenToAnnouncements() => announcementsQuery.snapshots().map(mapAnnouncements).handleError(
    (Object error, StackTrace stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'listen_announcements',
        filter: firebaseErrorFilter,
      );
      Error.throwWithStackTrace(error, stackTrace);
    },
  );

  /// Fetches the latest published announcements once, newest first
  Future<List<Announcement>> getAnnouncements() async {
    try {
      final snapshot = await announcementsQuery.get();
      return mapAnnouncements(snapshot);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Fetching announcements failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Fetches the current user's latest daily summaries once
  Future<List<DailySummary>> getDailySummaries() async {
    try {
      final uid = userUid;
      if (uid == null) {
        return const [];
      }

      final snapshot = await firestore
          .collection('users')
          .doc(uid)
          .collection('notificationDailySummaries')
          .orderBy(
            'summaryAt',
            descending: true,
          )
          .limit(
            remoteConfig.value.latestEntriesLimit,
          )
          .get();

      return snapshot.docs
          .map(
            (document) => DailySummary.fromMap(
              document.data(),
              id: document.id,
            ),
          )
          .toList();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Fetching daily summaries failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Deletes a `dailySummary` belonging to the current user from [Firebase]
  Future<bool> deleteDailySummary({required DailySummary dailySummary}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      await firestore.collection('users').doc(user.uid).collection('notificationDailySummaries').doc(dailySummary.id).delete();

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting daily summary failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Returns the support reply collection belonging to a signed-in user
  CollectionReference<Map<String, dynamic>> supportRepliesFor(String uid) => firestore.collection('users').doc(uid).collection('notificationSupportReplies');

  /// Fetches the current user's latest support replies once
  Future<List<SupportReply>> getSupportReplies() async {
    try {
      final uid = userUid;
      if (uid == null) {
        return const [];
      }

      final snapshot = await supportRepliesFor(uid)
          .orderBy(
            'sentAt',
            descending: true,
          )
          .limit(
            remoteConfig.value.latestEntriesLimit,
          )
          .get();

      return snapshot.docs
          .map(
            (document) => SupportReply.fromMap(
              document.data(),
              id: document.id,
            ),
          )
          .toList();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Fetching support replies failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Removes a support reply from the current user's history
  Future<bool> deleteSupportReply({required SupportReply supportReply}) async {
    try {
      final uid = userUid;
      if (uid == null) {
        return false;
      }

      await supportRepliesFor(uid).doc(supportReply.id).delete();
      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting the support reply failed',
        filter: firebaseErrorFilter,
      );
      log(
        'Deleting the support reply failed',
        error: error is FirebaseException ? error.code : error.runtimeType,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  /// Removes user-scoped resources before logging out of [Firebase]
  Future<void> logOut() async {
    try {
      final wasSignedIn = auth.currentUser != null;

      await beforeSignOut?.call();
      await auth.signOut();

      if (wasSignedIn) {
        track(
          AnalyticsEvent.logout,
        );
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Signing out failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Logs user into [Firebase]
  Future<({User? user, String? error})> loginUser({
    required String email,
    required String password,
  }) async {
    try {
      final userCredential = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = userCredential.user;

      if (user != null) {
        track(
          AnalyticsEvent.login,
          parameters: {
            'method': AuthProvider.email.name,
          },
        );
      } else {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.email.name,
            'reason': 'missing_user',
          },
        );
      }
      return (
        user: user,
        error: null,
      );
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'invalid-email' => 'firebaseErrorEmailInvalid'.tr(),
        'user-disabled' => 'firebaseErrorUserDisabled'.tr(),
        'user-not-found' => 'firebaseErrorUserNotFound'.tr(),
        'wrong-password' => 'firebaseErrorPasswordWrong'.tr(),
        'invalid-credential' => 'firebaseErrorInvalidCredential'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        _ => 'firebaseErrorLoginError'.tr(),
      };

      const reason = 'Email sign in failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        user: null,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Email sign in failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        user: null,
        error: 'firebaseErrorLoginError'.tr(),
      );
    }
  }

  /// Sends a password reset email through [Firebase]
  Future<({bool success, String? error})> sendPasswordResetEmail({
    required String email,
  }) async {
    try {
      await auth.sendPasswordResetEmail(email: email);

      track(
        AnalyticsEvent.passwordResetRequested,
      );

      return (
        success: true,
        error: null,
      );
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.passwordResetFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'invalid-email' => 'firebaseErrorEmailInvalid'.tr(),
        'user-disabled' => 'firebaseErrorUserDisabled'.tr(),
        'user-not-found' => 'firebaseErrorUserNotFound'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        _ => 'firebaseErrorPasswordResetError'.tr(),
      };

      const reason = 'Password reset email failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        success: false,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.passwordResetFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Password reset email failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        success: false,
        error: 'firebaseErrorPasswordResetError'.tr(),
      );
    }
  }

  /// Signs user in with Google and authenticates with [Firebase]
  Future<({User? user, String? error})> signInWithGoogle() async {
    try {
      await googleSignIn.initialize();

      if (!googleSignIn.supportsAuthenticate()) {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.google.name,
            'reason': 'unsupported',
          },
        );
        reportHandledError(
          error: StateError('unsupported'),
          stackTrace: StackTrace.current,
          reason: 'signInWithGoogle_unsupported',
        );
        return (
          user: null,
          error: 'firebaseErrorOperationNotAllowed'.tr(),
        );
      }

      final user = await googleSignIn.authenticate();
      final googleAuth = user.authentication;
      final idToken = googleAuth.idToken;

      if (idToken == null || idToken.isEmpty) {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.google.name,
            'reason': 'missing_token',
          },
        );
        reportHandledError(
          error: StateError('missing_token'),
          stackTrace: StackTrace.current,
          reason: 'signInWithGoogle_missing_token',
        );
        log('Google sign in returned no ID token');
        return (
          user: null,
          error: 'firebaseErrorInvalidCredential'.tr(),
        );
      }

      final credential = GoogleAuthProvider.credential(
        idToken: idToken,
      );

      final userCredential = await auth.signInWithCredential(credential);

      logSocialAuthentication(
        credential: userCredential,
        provider: AuthProvider.google,
      );

      await saveUserMetadata(
        user: userCredential.user,
        providerName: user.displayName,
      );

      return (
        user: userCredential.user,
        error: null,
      );
    } on GoogleSignInException catch (error, stackTrace) {
      final errorMessage = switch (error.code) {
        GoogleSignInExceptionCode.unknownError => 'firebaseGoogleErrorUnknown'.tr(),
        GoogleSignInExceptionCode.canceled => 'firebaseGoogleErrorCanceled'.tr(),
        GoogleSignInExceptionCode.interrupted => 'firebaseGoogleErrorInterrupted'.tr(),
        GoogleSignInExceptionCode.clientConfigurationError => 'firebaseGoogleErrorClientConfigurationError'.tr(),
        GoogleSignInExceptionCode.providerConfigurationError => 'firebaseGoogleErrorProviderConfigurationError'.tr(),
        GoogleSignInExceptionCode.uiUnavailable => 'firebaseGoogleErrorUIUnavailable'.tr(),
        GoogleSignInExceptionCode.userMismatch => 'firebaseGoogleErrorUserMismatch'.tr(),
      };

      if (error.code == GoogleSignInExceptionCode.canceled) {
        track(
          AnalyticsEvent.loginCancelled,
          parameters: {
            'method': AuthProvider.google.name,
            'reason': 'cancelled',
          },
        );
      } else {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.google.name,
            'reason': error.code.name,
          },
        );
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'google_sign_in',
          information: [
            error.code.name,
          ],
        );
        log(
          'Google sign in failed',
          error: error.code.name,
        );
      }
      return (
        user: null,
        error: errorMessage,
      );
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.google.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'account-exists-with-different-credential' => 'firebaseErrorAccountExistsWithDifferentCredential'.tr(),
        'invalid-credential' => 'firebaseErrorInvalidCredential'.tr(),
        'user-disabled' => 'firebaseErrorUserDisabled'.tr(),
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        _ => 'firebaseGoogleErrorLoginError'.tr(),
      };

      const reason = 'Google sign in failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        user: null,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.google.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Google sign in failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        user: null,
        error: 'firebaseGoogleErrorLoginError'.tr(),
      );
    }
  }

  /// Signs user in with Apple and authenticates with [Firebase]
  Future<({User? user, String? error})> signInWithApple() async {
    try {
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      if (credential.identityToken == null || credential.identityToken!.isEmpty) {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.apple.name,
            'reason': 'missing_token',
          },
        );
        reportHandledError(
          error: StateError('missing_token'),
          stackTrace: StackTrace.current,
          reason: 'signInWithApple_missing_token',
        );
        log('Apple sign in returned no identity token');
        return (
          user: null,
          error: 'firebaseErrorInvalidCredential'.tr(),
        );
      }

      final oauthCredential = OAuthProvider('apple.com').credential(
        idToken: credential.identityToken,
        accessToken: credential.authorizationCode,
      );

      final userCredential = await auth.signInWithCredential(oauthCredential);

      logSocialAuthentication(
        credential: userCredential,
        provider: AuthProvider.apple,
      );

      final appleName =
          [
                credential.givenName,
                credential.familyName,
              ]
              .whereType<String>()
              .map(
                (part) => part.trim(),
              )
              .where(
                (part) => part.isNotEmpty,
              )
              .join(' ');

      await saveUserMetadata(
        user: userCredential.user,
        providerName: appleName,
      );

      return (
        user: userCredential.user,
        error: null,
      );
    } on SignInWithAppleAuthorizationException catch (error, stackTrace) {
      final errorMessage = switch (error.code) {
        AuthorizationErrorCode.canceled => 'firebaseAppleErrorCanceled'.tr(),
        AuthorizationErrorCode.failed => 'firebaseAppleErrorFailed'.tr(),
        AuthorizationErrorCode.invalidResponse => 'firebaseAppleErrorInvalidResponse'.tr(),
        AuthorizationErrorCode.notHandled => 'firebaseAppleErrorNotHandled'.tr(),
        AuthorizationErrorCode.notInteractive => 'firebaseAppleErrorNotInteractive'.tr(),
        AuthorizationErrorCode.unknown => 'firebaseAppleErrorUnknown'.tr(),
        AuthorizationErrorCode.credentialExport => 'firebaseAppleErrorCredentialExport'.tr(),
        AuthorizationErrorCode.credentialImport => 'firebaseAppleErrorCredentialImport'.tr(),
        AuthorizationErrorCode.matchedExcludedCredential => 'firebaseAppleErrorMatchedExcludedCredential'.tr(),
      };

      if (error.code == AuthorizationErrorCode.canceled) {
        track(
          AnalyticsEvent.loginCancelled,
          parameters: {
            'method': AuthProvider.apple.name,
            'reason': 'cancelled',
          },
        );
      } else {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.apple.name,
            'reason': error.code.name,
          },
        );
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'apple_sign_in',
          information: [
            error.code.name,
          ],
        );
        log(
          'Apple sign in failed',
          error: error.code.name,
        );
      }
      return (user: null, error: errorMessage);
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.apple.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'account-exists-with-different-credential' => 'firebaseErrorAccountExistsWithDifferentCredential'.tr(),
        'invalid-credential' => 'firebaseErrorInvalidCredential'.tr(),
        'user-disabled' => 'firebaseErrorUserDisabled'.tr(),
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        _ => 'firebaseAppleErrorLoginError'.tr(),
      };

      const reason = 'Apple sign in failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        user: null,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.apple.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Apple sign in failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        user: null,
        error: 'firebaseAppleErrorLoginError'.tr(),
      );
    }
  }

  /// Signs user in anonymously with [Firebase]
  Future<({User? user, String? error})> signInAnonymously() async {
    try {
      final userCredential = await auth.signInAnonymously();
      final user = userCredential.user;

      if (user != null) {
        track(
          AnalyticsEvent.login,
          parameters: {
            'method': AuthProvider.anonymous.name,
          },
        );
      } else {
        track(
          AnalyticsEvent.loginFailed,
          parameters: {
            'method': AuthProvider.anonymous.name,
            'reason': 'missing_user',
          },
        );
      }
      return (
        user: user,
        error: null,
      );
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.anonymous.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        _ => 'firebaseAnonymousErrorLoginError'.tr(),
      };

      const reason = 'Anonymous sign in failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        user: null,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': AuthProvider.anonymous.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Anonymous sign in failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        user: null,
        error: 'firebaseAnonymousErrorLoginError'.tr(),
      );
    }
  }

  /// Registers a user with email and password in [Firebase]
  Future<({User? user, String? error})> registerUser({
    required String email,
    required String password,
    required String name,
  }) async {
    try {
      final userCredential = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final user = userCredential.user;

      if (user == null) {
        track(
          AnalyticsEvent.signUpFailed,
          parameters: {
            'method': AuthProvider.email.name,
            'reason': 'missing_user',
          },
        );
        reportHandledError(
          error: StateError('missing_user'),
          stackTrace: StackTrace.current,
          reason: 'registerUser_missing_user',
        );
        log('Email registration returned no user');
        return (
          user: null,
          error: 'firebaseErrorUserNull'.tr(),
        );
      }

      track(
        AnalyticsEvent.signUp,
        parameters: {
          'method': AuthProvider.email.name,
        },
      );

      await saveUserMetadata(
        user: user,
        providerName: name,
      );

      return (
        user: user,
        error: null,
      );
    } on FirebaseAuthException catch (error, stackTrace) {
      track(
        AnalyticsEvent.signUpFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': error.code,
        },
      );
      final errorMessage = switch (error.code) {
        'email-already-in-use' => 'firebaseErrorEmailAlreadyInUse'.tr(),
        'invalid-email' => 'firebaseErrorEmailInvalid'.tr(),
        'operation-not-allowed' => 'firebaseErrorOperationNotAllowed'.tr(),
        'weak-password' => 'firebaseErrorWeakPassword'.tr(),
        'too-many-requests' => 'firebaseErrorTooManyRequests'.tr(),
        _ => 'firebaseErrorRegisterError'.tr(),
      };

      const reason = 'Email registration failed';
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: reason,
        filter: firebaseErrorFilter,
      );
      logFirebaseAuthFailure(
        reason,
        error,
      );

      return (
        user: null,
        error: errorMessage,
      );
    } catch (error, stackTrace) {
      track(
        AnalyticsEvent.signUpFailed,
        parameters: {
          'method': AuthProvider.email.name,
          'reason': 'request',
        },
      );
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Email registration failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (
        user: null,
        error: 'firebaseErrorRegisterError'.tr(),
      );
    }
  }

  /// Records either account creation or sign-in after successful social authentication
  void logSocialAuthentication({
    required UserCredential credential,
    required AuthProvider provider,
  }) {
    if (credential.user == null) {
      track(
        AnalyticsEvent.loginFailed,
        parameters: {
          'method': provider.name,
          'reason': 'missing_user',
        },
      );
      return;
    }

    track(
      credential.additionalUserInfo?.isNewUser == true ? AnalyticsEvent.signUp : AnalyticsEvent.login,
      parameters: {
        'method': provider.name,
      },
    );
  }

  /// Logs provider codes and keeps ordinary credential rejections in debug builds
  void logFirebaseAuthFailure(String message, FirebaseAuthException error) {
    final code = error.code;
    final isCredentialRejection = switch (code) {
      'invalid-email' || 'user-not-found' || 'wrong-password' || 'invalid-credential' || 'email-already-in-use' || 'weak-password' => true,
      _ => false,
    };

    if (!isCredentialRejection || kDebugMode) {
      log(
        message,
        level: isCredentialRejection ? 500 : 900,
        error: code,
      );
    }
  }

  /// Saves available user metadata without replacing existing values
  Future<void> saveUserMetadata({
    required User? user,
    required String? providerName,
  }) async {
    try {
      if (user == null) {
        return;
      }

      final displayName = user.displayName?.trim();
      final fallbackName = providerName?.trim();
      final name = (displayName?.isNotEmpty ?? false)
          ? displayName
          : (fallbackName?.isNotEmpty ?? false)
          ? fallbackName
          : null;

      final document = firestore.collection('users').doc(user.uid);
      final registeredAt = user.metadata.creationTime ?? DateTime.now();

      await firestore.runTransaction((transaction) async {
        final snapshot = await transaction.get(document);
        final data = snapshot.data();
        final existingUserMetrics = data != null ? UserMetrics.fromMap(data) : null;
        final existingName = existingUserMetrics?.name?.trim();
        final hasExistingName = existingName != null && existingName.isNotEmpty;
        final hasExistingRegistrationDate = existingUserMetrics?.registeredAt != null;

        if (hasExistingName && hasExistingRegistrationDate) {
          return;
        }

        final userMetrics = UserMetrics(
          registeredAt: existingUserMetrics?.registeredAt ?? registeredAt,
          name: hasExistingName ? existingName : name,
        );

        transaction.set(
          document,
          userMetrics.toMap(
            includeMetrics: false,
          ),
          SetOptions(merge: true),
        );
      });
    } catch (error, stackTrace) {
      /// The provider already authenticated the user, so this is only a profile failure
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Saving user metadata failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
    }
  }

  /// Requests durable deletion of the current user's account and signs out locally
  /// Calls [onReauthenticated] before deletion and stops if it returns false
  /// Email users must provide [email] and [password] for reauthentication
  Future<bool> deleteUser({
    required Future<bool> Function() onReauthenticated,
    String? email,
    String? password,
  }) async {
    var stage = 'reauthenticate';
    track(
      AnalyticsEvent.accountDeletionStarted,
    );

    try {
      final user = auth.currentUser;

      if (user == null) {
        track(
          AnalyticsEvent.accountDeletionFailed,
        );
        return false;
      }

      final provider = authProvider;

      final reauthenticationResult = switch (provider) {
        AuthProvider.google => (
          success: await reauthenticateWithGoogle(user),
          appleAuthorizationCode: null,
        ),

        AuthProvider.apple => await reauthenticateWithApple(user),

        AuthProvider.email => (
          success: await reauthenticateWithEmail(
            user,
            email: email,
            password: password,
          ),
          appleAuthorizationCode: null,
        ),

        AuthProvider.anonymous => (
          success: true,
          appleAuthorizationCode: null,
        ),
        null => (
          success: false,
          appleAuthorizationCode: null,
        ),
      };

      if (!reauthenticationResult.success) {
        track(
          AnalyticsEvent.accountDeletionFailed,
        );

        return false;
      }

      stage = 'refresh_token';
      await user.getIdToken(true);

      stage = 'start_deletion';
      if (auth.currentUser?.uid != user.uid || !await onReauthenticated() || auth.currentUser?.uid != user.uid) {
        track(
          AnalyticsEvent.accountDeletionCancelled,
        );
        return false;
      }

      final appleAuthorizationCode = reauthenticationResult.appleAuthorizationCode;

      if (appleAuthorizationCode != null) {
        stage = 'revoke_apple_token';
        await auth.revokeTokenWithAuthorizationCode(
          appleAuthorizationCode,
        );
      }

      if (provider == AuthProvider.google) {
        stage = 'disconnect_google';
        await googleSignIn.disconnect();
      }

      stage = 'request_deletion';
      final request = AccountDeletionRequest(expectedUid: user.uid);
      await functions.httpsCallable('requestAccountDeletion').call(request.toMap());
      track(
        AnalyticsEvent.deleteAccount,
      );

      // The backend owns the job once the callable acknowledges it
      if (auth.currentUser?.uid == user.uid) {
        try {
          await auth.signOut();
        } catch (error, stackTrace) {
          reportHandledError(
            error: error,
            stackTrace: stackTrace,
            reason: 'account_deletion_sign_out',
            filter: firebaseErrorFilter,
          );
        }
      }

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'account_deletion_$stage',
        filter: firebaseErrorFilter,
      );
      track(
        AnalyticsEvent.accountDeletionFailed,
      );

      log(
        'User deletion failed',
        error: error,
      );
      return false;
    }
  }

  /// Reauthenticates an email/password user
  Future<bool> reauthenticateWithEmail(
    User user, {
    required String? email,
    required String? password,
  }) async {
    try {
      if (email == null || password == null) {
        log(
          'Email reauthentication failed',
          error: 'Email and password are required',
        );
        return false;
      }

      final credential = EmailAuthProvider.credential(
        email: email,
        password: password,
      );
      final userCredential = await user.reauthenticateWithCredential(credential);

      return userCredential.user != null;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Email reauthentication failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Reauthenticates a Google user
  Future<bool> reauthenticateWithGoogle(User user) async {
    try {
      await googleSignIn.initialize();

      if (!googleSignIn.supportsAuthenticate()) {
        return false;
      }

      final googleUser = await googleSignIn.authenticate();
      final idToken = googleUser.authentication.idToken;

      if (idToken == null || idToken.isEmpty) {
        return false;
      }

      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await user.reauthenticateWithCredential(credential);

      return userCredential.user != null;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Google reauthentication failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Reauthenticates an Apple user and returns Apple authorization code
  Future<ReauthenticationResult> reauthenticateWithApple(User user) async {
    try {
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final identityToken = appleCredential.identityToken;

      if (identityToken == null || identityToken.isEmpty) {
        return (
          success: false,
          appleAuthorizationCode: null,
        );
      }

      final credential = OAuthProvider('apple.com').credential(
        idToken: identityToken,
        accessToken: appleCredential.authorizationCode,
      );
      final userCredential = await user.reauthenticateWithCredential(credential);

      return (
        success: userCredential.user != null,
        appleAuthorizationCode: appleCredential.authorizationCode,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Apple reauthentication failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return (success: false, appleAuthorizationCode: null);
    }
  }

  ///
  /// USER METRICS
  ///

  /// Fetches `userMetrics` from the current user's document in [Firebase]
  Future<UserMetrics?> getUserMetrics() async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return null;
      }

      final snapshot = await firestore.collection('users').doc(user.uid).get();
      final data = snapshot.data();

      if (data == null) {
        return null;
      }

      return UserMetrics.fromMap(data);
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Getting user metrics failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Listens for real-time changes to `userMetrics` in the current user's document in [Firebase]
  Stream<UserMetrics?> listenToUserMetrics() async* {
    try {
      final user = auth.currentUser;

      if (user == null) {
        yield null;
        return;
      }

      final document = firestore.collection('users').doc(user.uid);

      await for (final snapshot in document.snapshots()) {
        final data = snapshot.data();

        if (data == null) {
          yield null;
          continue;
        }

        yield UserMetrics.fromMap(data);
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Listening to user metrics failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      yield null;
    }
  }

  /// Writes `userMetrics` to the current user's document in [Firebase]
  Future<bool> writeUserMetrics({required UserMetrics newUserMetrics}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final document = firestore.collection('users').doc(user.uid);

      await document.set(
        newUserMetrics.toMap(),
        SetOptions(merge: true),
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Writing user metrics failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Updates only the `name` in the current user's document in [Firebase]
  Future<bool> updateUserName({required String newName}) async {
    final name = newName.trim();
    if (name.isEmpty) {
      return false;
    }

    try {
      final user = auth.currentUser;
      if (user == null) {
        return false;
      }

      final userMetrics = UserMetrics(
        name: name,
      );

      await firestore
          .collection('users')
          .doc(user.uid)
          .set(
            userMetrics.toMap(
              includeMetrics: false,
            ),
            SetOptions(merge: true),
          );

      track(
        AnalyticsEvent.accountNameChanged,
      );
      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Updating user name failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Updates `userMetrics` in the current user's document in [Firebase]
  Future<bool> updateUserMetrics({required UserMetrics newUserMetrics}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final document = firestore.collection('users').doc(user.uid);

      await document.set(
        newUserMetrics.toMap(),
        SetOptions(merge: true),
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Updating user metrics failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Deletes `userMetrics` from the current user's document in [Firebase]
  Future<bool> deleteUserMetrics({
    required bool onlyMacros,
  }) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final document = firestore.collection('users').doc(user.uid);

      await document.update(UserMetrics.deletionMap(includeMetrics: !onlyMacros));
      track(
        onlyMacros ? AnalyticsEvent.macroGoalsDeleted : AnalyticsEvent.userMetricsDeleted,
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting user metrics failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  ///
  /// MEALS
  ///

  /// Deletes unfinished manual meals and AI requests older than five minutes
  Future<void> deleteAbandonedLoadingMeals() async {
    try {
      final user = await auth.authStateChanges().where((user) => user != null).cast<User>().first;
      final cutoff = DateTime.now().subtract(
        BokunSpizeDurations.loadingMealsCutoff,
      );

      final snapshot = await firestore
          .collection('users')
          .doc(user.uid)
          .collection('meals')
          .where(
            'isLoading',
            isEqualTo: true,
          )
          .get(
            const GetOptions(
              source: Source.server,
            ),
          );
      final abandonedMeals = snapshot.docs.where(
        (document) => isAbandonedLoadingMeal(document, cutoff),
      );

      for (final document in abandonedMeals) {
        if (auth.currentUser?.uid != user.uid) {
          return;
        }

        /// Recheck the latest state so a meal completed since the query survives
        await firestore.runTransaction(
          (transaction) async {
            final current = await transaction.get(
              document.reference,
            );
            if (isAbandonedLoadingMeal(current, cutoff)) {
              transaction.delete(
                document.reference,
              );
            }
          },
        );
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting abandoned loading meals failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
    }
  }

  /// Checks the current loading state and uses the request time for AI meals
  bool isAbandonedLoadingMeal(
    DocumentSnapshot<Map<String, dynamic>> document,
    DateTime cutoff,
  ) {
    final meal = parseMealDocument(document);
    if (meal == null || !meal.isLoading) {
      return false;
    }

    return switch (meal.metadata.methodOfCreation) {
      MealCreationMethod.manual => true,
      MealCreationMethod.ai => meal.createdAt?.isBefore(cutoff) ?? false,
      MealCreationMethod.copied => false,
    };
  }

  /// Fetches `meals` from [Firebase]
  Future<List<Meal>?> getMeals({required String languageCode}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return null;
      }

      Query<Map<String, dynamic>> query = firestore.collection('users').doc(user.uid).collection('meals');

      query = query.orderBy(
        'mealDateTime',
        descending: true,
      );

      final snapshot = await query.get();

      return snapshot.docs
          .map(
            (document) => parseMealDocument(
              document,
              languageCode: languageCode,
            ),
          )
          .whereType<Meal>()
          .toList();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Getting meals failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Listens for real-time changes to `meals` created on [date] in [Firebase]
  Stream<List<Meal>> listenToMeals({
    required DateTime date,
    required String languageCode,
  }) async* {
    try {
      final user = auth.currentUser;

      if (user == null) {
        throw StateError('User is not authenticated');
      }

      final startOfDay = DateTime(
        date.year,
        date.month,
        date.day,
      );
      final startOfNextDay = DateTime(
        date.year,
        date.month,
        date.day + 1,
      );

      Query<Map<String, dynamic>> query = firestore.collection('users').doc(user.uid).collection('meals');

      query = query
          .where(
            'mealDateTime',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfDay),
          )
          .where(
            'mealDateTime',
            isLessThan: Timestamp.fromDate(startOfNextDay),
          )
          .orderBy(
            'mealDateTime',
            descending: true,
          );

      await for (final snapshot in query.snapshots()) {
        yield snapshot.docs
            .map(
              (document) => parseMealDocument(
                document,
                languageCode: languageCode,
              ),
            )
            .whereType<Meal>()
            .toList();
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Listening to meals failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      rethrow;
    }
  }

  /// Adds a new `meal` into [Firebase]
  Future<bool> writeMeal({
    required Meal newMeal,
    bool preserveLocalizedData = false,
  }) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('meals');

      await collection.doc(newMeal.id).set(newMeal.toCreateMap(preserveLocalizedData: preserveLocalizedData));

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Writing meal failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Asks the backend whether the user has a free attempt or an active subscription
  Future<bool> checkAIMealAccess() async {
    try {
      final response = await functions.httpsCallable('checkAIMealAccess').call();
      return response.data as bool;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Checking AI meal access failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Check the server-managed sandbox permission for the purchasing account
  Future<bool> isSubscriptionTester(String uid) async {
    final snapshot = await firestore
        .collection('users')
        .doc(uid)
        .get(
          const GetOptions(
            source: Source.server,
          ),
        );

    return snapshot.data()?['isSubscriptionTester'] == true;
  }

  /// Watch the remaining free AI meals for the current account
  Stream<int?> listenToAIMealAllowance() async* {
    final uid = userUid;

    if (uid == null) {
      yield null;
      return;
    }

    final updates = StreamController<int?>();
    AIMealWeeklyUsage? usage;
    int? weeklyLimit;
    Timer? weekReset;

    /// Marks usage as unknown until the next successful snapshot
    void handleUsageError(Object error, StackTrace stackTrace) {
      weekReset?.cancel();
      usage = null;
      updates.add(null);
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'listen_ai_meal_allowance_usage',
      );
    }

    /// Keep usage intact while the shared allowance is unavailable
    void handleLimitError(Object error, StackTrace stackTrace) {
      weekReset?.cancel();
      weeklyLimit = null;
      updates.add(null);

      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'listen_ai_meal_allowance_limit',
      );
    }

    /// Recalculate after either snapshot or at the next Monday in Zagreb
    void updateAllowance() {
      weekReset?.cancel();
      try {
        final attempts = usage?.completed;

        final limit = weeklyLimit;
        if (attempts == null || limit == null) {
          updates.add(null);
          return;
        }

        final now = inTimezone(DateTime.now(), defaultTimezone);
        final daysSinceMonday = now.weekday - DateTime.monday;
        final weekStart = dateTimeInTimezone(defaultTimezone, now.year, now.month, now.day - daysSinceMonday);
        final nextWeekStart = dateTimeInTimezone(defaultTimezone, now.year, now.month, now.day - daysSinceMonday + 7);

        final used = attempts
            .where(
              (attempt) => !attempt.isBefore(weekStart),
            )
            .length;

        updates.add(
          (limit - used).clamp(0, limit),
        );

        weekReset = Timer(
          nextWeekStart.difference(now),
          updateAllowance,
        );
      } catch (error, stackTrace) {
        handleUsageError(error, stackTrace);
      }
    }

    AppLifecycleListener? lifecycleListener;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? usageSubscription;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? limitSubscription;
    try {
      limitSubscription = firestore.doc('appConfig/aiMealAllowance').snapshots().listen(
        (snapshot) {
          final limit = snapshot.data()?['ai_meal_free_weekly_limit'];
          weeklyLimit = limit is int && limit > 0 ? limit : null;
          updateAllowance();
        },
        onError: handleLimitError,
      );
      lifecycleListener = AppLifecycleListener(
        onResume: updateAllowance,
      );
      usageSubscription = firestore.collection('users').doc(uid).collection('weeklyAIMealTriggers').doc('successful').snapshots(includeMetadataChanges: true).listen(
        (snapshot) {
          try {
            usage = !snapshot.exists && snapshot.metadata.isFromCache ? null : AIMealWeeklyUsage.fromMap(snapshot.data());
            updateAllowance();
          } catch (error, stackTrace) {
            handleUsageError(error, stackTrace);
          }
        },
        onError: handleUsageError,
      );

      yield* updates.stream.distinct();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Listening to AI meal allowance failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      yield null;
    } finally {
      lifecycleListener?.dispose();
      weekReset?.cancel();
      try {
        await Future.wait([
          if (usageSubscription != null) usageSubscription.cancel(),
          if (limitSubscription != null) limitSubscription.cancel(),
        ]);
      } catch (error, stackTrace) {
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'Canceling AI meal allowance listener failed',
          filter: firebaseErrorFilter,
        );
        log('Canceling AI meal allowance listener failed', error: error, stackTrace: stackTrace);
      } finally {
        unawaited(updates.close());
      }
    }
  }

  /// Sends the meal to the callable and reads metrics from a successful response
  Future<GenerateAIMealResponse> generateAIMeal({
    required String mealId,
    required String languageCode,
    required File? imageFile,
  }) async {
    String? imageBase64;
    String? imageBlurHash;

    if (imageFile != null) {
      try {
        const maximumImageBytes = 5 * 1024 * 1024;
        final imageBytesFuture = imageFile.readAsBytes();
        final imageBlurHashFuture = generateMealImageBlurHash(imageFile);
        final imageBytes = await imageBytesFuture;

        imageBlurHash = await imageBlurHashFuture;

        if (imageBytes.isEmpty || imageBytes.length > maximumImageBytes) {
          log(
            'AI meal image rejected before calling Firebase',
            error: 'reason=${imageBytes.isEmpty ? 'empty_image' : 'image_too_large'}, bytes=${imageBytes.length}',
          );

          return (
            pending: false,
            failure: MealSaveFailure.imageUpload,
            metrics: null,
          );
        }

        imageBase64 = base64Encode(imageBytes);
      } catch (error, stackTrace) {
        reportHandledError(
          error: error,
          stackTrace: stackTrace,
          reason: 'Preparing AI meal image failed',
          filter: firebaseErrorFilter,
          logLocally: true,
        );

        return (
          pending: false,
          failure: MealSaveFailure.imageUpload,
          metrics: null,
        );
      }
    }

    final uid = auth.currentUser?.uid;

    try {
      final request = GenerateAIMealRequest(
        mealId: mealId,
        languageCode: languageCode,
        imageBase64: imageBase64,
        imageBlurHash: imageBlurHash,
      );
      final response = await functions.httpsCallable('generateAIMeal').call(request.toMap());
      final result = parseAIMealResponse(response.data);
      if (result != null) {
        return result;
      }

      reportHandledError(
        error: const FormatException(),
        stackTrace: StackTrace.current,
        reason: 'invalid_ai_meal_response',
      );
    } on FirebaseFunctionsException catch (error, stackTrace) {
      final accessError = AIMealAccessError.tryParse(error.code, error.details);
      if (accessError != null) {
        throw accessError;
      }

      if (error.code == 'resource-exhausted') {
        final quotaError = AIMealQuotaError.tryParse(
          error.details,
        );

        if (quotaError != null) {
          throw quotaError;
        }
      }

      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'generate_ai_meal',
        filter: firebaseErrorFilter,
      );
      log(
        'AI meal callable request failed',
        error: error.code,
      );

      if (const {'unauthenticated', 'permission-denied', 'invalid-argument', 'resource-exhausted', 'failed-precondition'}.contains(error.code)) {
        return (
          pending: false,
          failure: MealSaveFailure.request,
          metrics: null,
        );
      }
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'generate_ai_meal',
        filter: firebaseErrorFilter,
      );
      log(
        'AI meal callable request failed',
        error: error.runtimeType,
      );
    }

    return resolveInterruptedAIMeal(
      uid: uid,
      mealId: mealId,
    );
  }

  /// The app can lose the callable response while the backend still saves the meal
  Future<GenerateAIMealResponse> resolveInterruptedAIMeal({
    required String? uid,
    required String mealId,
  }) async {
    const requestFailure = (
      pending: false,
      failure: MealSaveFailure.request,
      metrics: null,
    );

    if (uid == null || uid != auth.currentUser?.uid) {
      return requestFailure;
    }

    try {
      final meal = firestore.collection('users').doc(uid).collection('meals').doc(mealId);

      /// Ignore cached placeholders and allow the callable its full execution window
      final snapshot = await meal
          .snapshots(
            includeMetadataChanges: true,
          )
          .where(
            (document) => document.data()?['isLoading'] == false || (!document.exists && !document.metadata.isFromCache),
          )
          .timeout(
            const Duration(seconds: 120),
          )
          .first
          /// A suspended timer can expire before Firestore reconnects on resume
          .onError<TimeoutException>(
            (error, stackTrace) => meal.get(
              const GetOptions(
                source: Source.server,
              ),
            ),
          );

      final data = snapshot.data();
      if (data == null || data['isLoading'] != false) {
        return requestFailure;
      }

      final errors = data['errors'];
      if (errors is List && errors.isNotEmpty) {
        final failure = switch (errors.first) {
          {'code': 'IMAGE_UPLOAD'} => MealSaveFailure.imageUpload,
          _ => MealSaveFailure.generation,
        };
        return (
          pending: false,
          failure: failure,
          metrics: null,
        );
      }

      return (
        pending: false,
        failure: null,
        metrics: null,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Could not confirm AI meal generation',
        filter: firebaseErrorFilter,
        logLocally: true,
      );

      return requestFailure;
    }
  }

  /// Updates a `meal` in [Firebase]
  Future<bool> updateMeal({
    required Meal newMeal,
    bool isEdit = false,
  }) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('meals');

      await collection.doc(newMeal.id).update(newMeal.toUpdateMap(isEdit: isEdit));

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Updating meal failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Updates a meal's date and edit metadata while preserving its other fields
  Future<bool> updateMealDateTime({
    required Meal meal,
    required DateTime mealDateTime,
  }) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final document = firestore.collection('users').doc(user.uid).collection('meals').doc(meal.id);

      await document.update(meal.toDateTimeUpdateMap(mealDateTime));

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Updating meal date and time failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Deletes a `meal` from [Firebase]
  Future<bool> deleteMeal({required Meal meal}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        track(
          AnalyticsEvent.mealDeleteFailed,
        );
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('meals');

      await collection.doc(meal.id).delete();

      track(
        AnalyticsEvent.mealDeleted,
      );

      if (meal.imageStoragePath != null) {
        return await deleteMealImageIfUnused(
          imageStoragePath: meal.imageStoragePath!,
        );
      }

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting meal failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      track(
        AnalyticsEvent.mealDeleteFailed,
      );
      return false;
    }
  }

  ///
  /// MEAL IMAGE
  ///

  /// Deletes a stored image only when no saved meal references it
  Future<bool> deleteMealImageIfUnused({required String imageStoragePath}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      /// Check all `meals` before deleting image
      final mealsUsingImage = await firestore
          .collection('users')
          .doc(user.uid)
          .collection('meals')
          .where(
            'imageStoragePath',
            isEqualTo: imageStoragePath,
          )
          .limit(1)
          .get(
            const GetOptions(
              source: Source.server,
            ),
          );

      if (mealsUsingImage.docs.isNotEmpty) {
        return true;
      }

      return await deleteMealImage(
        imageStoragePath: imageStoragePath,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting unused meal image failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Uploads a meal image and returns its `Storage` path with an optional `BlurHash`
  Future<MealImageUploadResult?> uploadMealImage({
    required File imageFile,
  }) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return null;
      }

      final imageId = const Uuid().v1();
      final ext = mealImageExtension(imageFile);
      final storagePath = 'users/${user.uid}/meal-images/$imageId.$ext';
      final imageReference = storage.ref(storagePath);
      final imageBlurHashFuture = generateMealImageBlurHash(imageFile);

      await imageReference.putFile(
        imageFile,
        SettableMetadata(
          contentType: mealImageContentType(ext),
          customMetadata: MealImageMetadata(imageId: imageId, userId: user.uid).toMap(),
        ),
      );

      return (
        imageStoragePath: storagePath,
        imageBlurHash: await imageBlurHashFuture,
      );
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Uploading meal image failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Deletes an uploaded meal image when it is no longer needed
  Future<bool> deleteMealImage({required String imageStoragePath}) async {
    try {
      try {
        await storage.ref(imageStoragePath).delete();
      } on FirebaseException catch (error) {
        if (error.code != 'object-not-found') {
          rethrow;
        }
      }

      await cache.removeMealImageDownloadUrl(
        imageStoragePath: imageStoragePath,
      );

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting meal image failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  ///
  /// WEIGHT TRACKS
  ///

  /// Fetches the newest weight measurements once, breaking timestamp ties by document ID
  Future<List<WeightTrack>?> getLatestWeightTracks({
    required int pageSize,
  }) async {
    try {
      final user = auth.currentUser;
      if (user == null) {
        return null;
      }

      final snapshot = await firestore
          .collection('users')
          .doc(user.uid)
          .collection('weightTracks')
          .orderBy('dateTime', descending: true)
          .orderBy(FieldPath.documentId, descending: true)
          .limit(pageSize)
          .get();

      return snapshot.docs.map(parseWeightTrackDocument).whereType<WeightTrack>().toList();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Fetching latest weight tracks failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Reads older measurements through the start of the comparison day, inclusive
  Future<List<WeightTrack>?> getWeightTracksInRange({
    required DateTime start,
    required DateTime before,
    required String? beforeId,
  }) async {
    try {
      final user = auth.currentUser;
      if (user == null) {
        return null;
      }

      // Only the initial query can split measurements with identical timestamps
      // A timestamp alone skips the entire previously loaded midnight boundary
      final snapshot = await firestore
          .collection('users')
          .doc(user.uid)
          .collection('weightTracks')
          .orderBy('dateTime', descending: true)
          .orderBy(FieldPath.documentId, descending: true)
          .startAfter([
            Timestamp.fromDate(before),
            if (beforeId != null) beforeId,
          ])
          .endAt(
            [Timestamp.fromDate(start)],
          )
          .get();

      return snapshot.docs.map(parseWeightTrackDocument).whereType<WeightTrack>().toList();
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Fetching weight tracks in range failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return null;
    }
  }

  /// Adds a new `weightTrack` into [Firebase]
  Future<bool> writeWeightTrack({required WeightTrack newWeightTrack}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('weightTracks');

      await collection.doc(newWeightTrack.id).set(newWeightTrack.toMap());

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Writing weight track failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Updates a `weightTrack` in [Firebase]
  Future<bool> updateWeightTrack({required WeightTrack newWeightTrack}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('weightTracks');

      await collection.doc(newWeightTrack.id).set(newWeightTrack.toMap());

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Updating weight track failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Deletes a `weightTrack` from [Firebase]
  Future<bool> deleteWeightTrack({required WeightTrack weightTrack}) async {
    try {
      final user = auth.currentUser;

      if (user == null) {
        return false;
      }

      final collection = firestore.collection('users').doc(user.uid).collection('weightTracks');

      await collection.doc(weightTrack.id).delete();

      return true;
    } catch (error, stackTrace) {
      reportHandledError(
        error: error,
        stackTrace: stackTrace,
        reason: 'Deleting weight track failed',
        filter: firebaseErrorFilter,
        logLocally: true,
      );
      return false;
    }
  }

  /// Exclude expected failures and include only allowlisted Firebase codes
  Iterable<String>? firebaseErrorFilter(Object error) {
    if (error is GoogleSignInException && error.code == GoogleSignInExceptionCode.canceled ||
        error is SignInWithAppleAuthorizationException && error.code == AuthorizationErrorCode.canceled ||
        error is SocketException ||
        error is TimeoutException) {
      return null;
    }

    final code = error is FirebaseException ? error.code : null;
    const reportableCodes = {
      'data-loss',
      'failed-precondition',
      'internal',
      'internal-error',
      'operation-not-allowed',
      'permission-denied',
      'unauthorized',
    };

    if (code != null && !reportableCodes.contains(code)) {
      return null;
    }

    return [
      if (code != null) 'firebase_code=$code',
    ];
  }
}
