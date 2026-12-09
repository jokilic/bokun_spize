import 'dart:async';
import 'dart:developer';
import 'dart:ui';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../constants/constants.dart';
import '../../constants/durations.dart';
import '../../services/firebase_service.dart';
import '../../services/notification_service.dart';
import '../../services/screen_service.dart';
import '../../services/theme_service.dart';
import '../../theme/extensions.dart';
import '../../util/dependencies.dart';
import '../../util/snackbars.dart';
import '../meals/meals_controller.dart';
import '../walks/walks_controller.dart';
import '../weights/weights_controller.dart';
import 'account_controller.dart';
import 'widgets/account_content.dart';

class AccountScreen extends StatefulWidget {
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  var isLoggingOut = false;
  var isDeletingAccount = false;
  var isConfirmingDeletion = false;

  late final NotificationService notification;

  bool get isAccountOperationInProgress => isLoggingOut || isDeletingAccount;

  @override
  void initState() {
    super.initState();

    notification = getIt.get<NotificationService>();

    registerIfNotInitialized<AccountController>(
      () => AccountController(
        firebase: getIt.get<FirebaseService>(),
        notification: notification,
        theme: getIt.get<ThemeService>(),
      ),
    );

    notification.pendingSupportReplyId.addListener(scheduleSupportReplyOpen);
    scheduleSupportReplyOpen();
  }

  @override
  void dispose() {
    notification.pendingSupportReplyId.removeListener(scheduleSupportReplyOpen);
    super.dispose();
  }

  /// Opens a tapped support reply after the Account screen has mounted
  void scheduleSupportReplyOpen() {
    if (notification.pendingSupportReplyId.value == null) {
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback(
      (_) {
        final messageId = notification.pendingSupportReplyId.value;
        if (!mounted || messageId == null) {
          return;
        }

        notification.pendingSupportReplyId.value = null;

        getIt.get<AccountController>().openSupportReplyFromNotification(
          context: context,
          messageId: messageId,
        );
      },
    );

    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Signs out and cancels user-specific listeners
  Future<void> handleLogOut() async {
    if (isAccountOperationInProgress || isConfirmingDeletion) {
      return;
    }

    if (mounted) {
      FocusManager.instance.primaryFocus?.unfocus();

      setState(
        () => isLoggingOut = true,
      );
    }

    try {
      await getIt.get<FirebaseService>().logOut();
    } catch (error) {
      log(
        'Signing out failed',
        error: error,
      );

      if (mounted) {
        setState(
          () => isLoggingOut = false,
        );
        showSnackbar(
          context,
          text: 'accountLogoutFailure'.tr(),
          icon: PhosphorIconsBold.warningOctagon,
        );
      }
      return;
    }

    await cleanUpAfterSignOut();
  }

  /// Reauthenticates before closing the sheet and showing account deletion progress
  Future<bool> handleDeleteAccount(String? password, Future<bool> Function() closeSheet) async {
    if (!mounted || isAccountOperationInProgress || isConfirmingDeletion) {
      return false;
    }

    isConfirmingDeletion = true;
    var isDeletionRequested = false;

    try {
      final firebase = getIt.get<FirebaseService>();

      isDeletionRequested = await firebase.deleteUser(
        onReauthenticated: () async {
          final didCloseSheet = await closeSheet();
          if (!mounted || !didCloseSheet) {
            return false;
          }

          setState(
            () => isDeletingAccount = true,
          );

          await WidgetsBinding.instance.endOfFrame;
          return mounted;
        },
        email: firebase.userEmail,
        password: password,
      );
    } catch (error) {
      log(
        'Deleting account failed',
        error: error,
      );
    } finally {
      isConfirmingDeletion = false;
    }

    if (isDeletionRequested) {
      await cleanUpAfterSignOut();
    } else if (mounted && isDeletingAccount) {
      setState(
        () => isDeletingAccount = false,
      );
      showSnackbar(
        context,
        text: 'accountDeleteFailure'.tr(),
        icon: PhosphorIconsBold.warningOctagon,
      );
    }

    return isDeletionRequested;
  }

  /// Resets navigation and unregisters user-specific controllers after sign-out
  Future<void> cleanUpAfterSignOut() async {
    try {
      /// Reset the default tab for the next sign-in
      getIt.get<ScreenService>().changeNavigationBarItem(
        MainScreenItem.meals,
        trackView: false,
      );

      await Future.wait([
        unRegisterIfNotDisposed<MealsController>(),
        unRegisterIfNotDisposed<WeightsController>(),
        unRegisterIfNotDisposed<WalksController>(),
        unRegisterIfNotDisposed<AccountController>(),
      ]);
    } catch (error) {
      log(
        'Cleaning up after sign-out failed',
        error: error,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ///
      /// ACCOUNT CONTENT
      ///
      ExcludeFocus(
        excluding: isAccountOperationInProgress,
        child: AccountContent(
          onLogOut: handleLogOut,
          onDeleteAccount: handleDeleteAccount,
        ),
      ),

      ///
      /// ASYNC WORK OVERLAY
      ///
      if (isAccountOperationInProgress) ...[
        ClipRect(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(
              begin: 0,
              end: modalBackdropBlurSigma,
            ),
            duration: BokunSpizeDurations.animation,
            curve: Curves.ease,
            builder: (context, blurSigma, child) => BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: blurSigma,
                sigmaY: blurSigma,
              ),
              child: child,
            ),
            child: const ModalBarrier(
              color: Colors.transparent,
              dismissible: false,
            ),
          ),
        ),
        BlockSemantics(
          child: Animate(
            effects: const [
              FadeEffect(
                duration: BokunSpizeDurations.animation,
                curve: Curves.easeOut,
              ),
              MoveEffect(
                begin: Offset(0, 18),
                end: Offset.zero,
                duration: BokunSpizeDurations.animation,
                curve: Curves.easeOutCubic,
              ),
              ScaleEffect(
                begin: Offset(0.98, 0.98),
                end: Offset(1, 1),
                alignment: Alignment.topCenter,
                duration: BokunSpizeDurations.animation,
                curve: Curves.easeOutCubic,
              ),
            ],
            child: Center(
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: context.colors.scaffoldBackground,
                  borderRadius: BorderRadius.circular(listTileRadius),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 80,
                      vertical: 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(100),
                          child: Container(
                            padding: const EdgeInsets.all(listTileIconRadius / 3),
                            color: context.colors.carbs,
                            child: Animate(
                              onPlay: (controller) => controller.repeat(),
                              effects: const [
                                RotateEffect(
                                  duration: BokunSpizeDurations.loadingSpinnerAnimation,
                                ),
                              ],
                              child: PhosphorIcon(
                                PhosphorIconsBold.spinner,
                                color: context.colors.buttonText,
                                size: listTileIconRadius / 1.5,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        Text(
                          (isDeletingAccount ? 'accountDeleteProgressTitle' : 'accountLogoutProgressTitle').tr(),
                          style: context.textStyles.appBarTitle,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          (isDeletingAccount ? 'accountDeleteProgressSubtitle' : 'accountLogoutProgressSubtitle').tr(),
                          style: context.textStyles.listTileSubtitle,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}
