import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:purchases_flutter/purchases_flutter.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../services/subscriptions_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/snackbars.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/animated_sheet_scroll_view.dart';
import 'paywall_controller.dart';
import 'widgets/paywall_list_tile.dart';

class PaywallSheet extends WatchingStatefulWidget {
  @override
  State<PaywallSheet> createState() => PaywallSheetState();
}

class PaywallSheetState extends State<PaywallSheet> {
  final restorePurchasesRecognizer = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();

    registerIfNotInitialized<PaywallController>(
      () => PaywallController(
        subscriptions: getIt.get<SubscriptionsService>(),
      ),
      afterRegister: (controller) => controller.init(),
    );
  }

  @override
  void dispose() {
    restorePurchasesRecognizer.dispose();
    unRegisterIfNotDisposed<PaywallController>();

    super.dispose();
  }

  /// Closes the sheet on activation or shows billing feedback once per action
  Future<void> handleBillingAction(
    BuildContext context, {
    required Future<bool> Function() action,
    required PaywallFeedback? Function() getFeedbackMessage,
  }) async {
    /// Trigger passed `action`
    final isActive = await action();

    /// Sheet isn't mounted anymore, don't do anything
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    /// Function returned `true`, dismiss sheet with the result
    if (isActive) {
      Navigator.of(context).pop(true);
      return;
    }

    /// `feedback` exists, trigger snacbar
    if (getFeedbackMessage() case final feedback?) {
      showSnackbar(
        context,
        icon: PhosphorIconsBold.info,
        text: switch (feedback) {
          PaywallFeedback.purchaseInactive => 'paywallFeedbackPurchaseInactive'.tr(
            args: ['appName'.tr()],
          ),
          PaywallFeedback.purchaseFailed => 'paywallFeedbackPurchaseFailed'.tr(),
          PaywallFeedback.noPurchasesToRestore => 'paywallFeedbackNoPurchasesToRestore'.tr(),
          PaywallFeedback.restoreFailed => 'paywallFeedbackRestoreFailed'.tr(),
          PaywallFeedback.purchasePending => 'paywallFeedbackPurchasePending'.tr(),
        },
      );
    }
  }

  /// Pulses paywall actions while the package loads
  Widget animatePackageLoading({
    required bool isLoading,
    required Widget child,
  }) {
    if (!isLoading) {
      return child;
    }

    return Animate(
      onPlay: (controller) => controller.loop(
        reverse: true,
        min: 0.6,
      ),
      effects: const [
        FadeEffect(
          duration: BokunSpizeDurations.shimmer,
          curve: Curves.easeIn,
        ),
      ],
      child: child,
    );
  }

  /// Disable the main button while busy or return the retry or purchase action
  Function()? onPressed(
    BuildContext context, {
    required Future<void> Function() loadPackage,
    required Future<bool> Function() purchasePackage,
    required PaywallFeedback? Function() getFeedbackMessage,
    required bool billingActionsDisabled,
    required bool showRetry,
  }) {
    if (billingActionsDisabled) {
      return null;
    }

    if (showRetry) {
      return loadPackage;
    }

    return () => handleBillingAction(
      context,
      action: purchasePackage,
      getFeedbackMessage: getFeedbackMessage,
    );
  }

  /// Show the retry label, loading label or monthly price
  String getButtonText({
    required StoreProduct? storeProduct,
    required PaywallPackageStatus packageStatus,
    required bool showRetry,
  }) {
    /// Return retry text
    if (showRetry) {
      return 'paywallRetryButton'.tr();
    }

    final packagePricePerMonth = storeProduct?.pricePerMonth;
    final packagePriceCurrency = storeProduct?.currencyCode;

    /// Return loading text
    if (packageStatus == PaywallPackageStatus.loading || packagePricePerMonth == null || packagePriceCurrency == null) {
      return 'paywallUnlockButtonLoading'.tr();
    }

    /// Return monthly price
    return 'paywallUnlockButton'.tr(
      args: [
        '$packagePricePerMonth',
        packagePriceCurrency,
      ],
    );
  }

  /// Use red for retry and error states and the primary color otherwise
  Color getButtonColor(
    BuildContext context, {
    required bool useRed,
  }) => useRed ? context.colors.delete : context.colors.protein;

  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<PaywallController>();
    final state = watchIt<PaywallController>().value;

    final packageStatus = state.packageStatus;

    final isPackageLoading = packageStatus == PaywallPackageStatus.loading;
    final isPackageError = packageStatus == PaywallPackageStatus.error;
    final showRetry = packageStatus == PaywallPackageStatus.empty || isPackageError;

    final buttonColor = getButtonColor(context, useRed: showRetry);
    final restoreColor = getButtonColor(context, useRed: isPackageError);

    final billingActionsDisabled = isPackageLoading || state.isBillingInProgress;
    final restoreDisabled = billingActionsDisabled || isPackageError;

    return ScaffoldMessenger(
      child: Builder(
        builder: (context) {
          restorePurchasesRecognizer.onTap = () => handleBillingAction(
            context,
            action: controller.restorePurchases,
            getFeedbackMessage: () => controller.value.feedbackMessage,
          );

          return Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(listTileRadius),
                child: ColoredBox(
                  color: context.colors.scaffoldBackground,
                  child: AnimatedSheetScrollView(
                    slivers: [
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 24),
                      ),

                      ///
                      /// TITLE & CLOSE BUTTON
                      ///
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                        sliver: SliverToBoxAdapter(
                          child: Animate(
                            delay: BokunSpizeDurations.stateTransitionStagger,
                            effects: const [
                              FadeEffect(
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOut,
                              ),
                              MoveEffect(
                                begin: Offset(0, 10),
                                end: Offset.zero,
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ],
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                ///
                                /// PLACEHOLDER BUTTON
                                ///
                                Opacity(
                                  opacity: 0,
                                  child: IgnorePointer(
                                    child: IconButton(
                                      onPressed: null,
                                      icon: const PhosphorIcon(
                                        PhosphorIconsBold.x,
                                        size: 22,
                                      ),
                                      style: IconButton.styleFrom(
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.all(10),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(100),
                                        ),
                                        backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                                        foregroundColor: context.colors.text,
                                      ),
                                    ),
                                  ),
                                ),

                                ///
                                /// TITLE
                                ///
                                Expanded(
                                  child: Text(
                                    '${'appName'.tr()}+',
                                    style: context.textStyles.sheetTitle,
                                    textAlign: TextAlign.center,
                                  ),
                                ),

                                ///
                                /// CLOSE BUTTON
                                ///
                                IconButton(
                                  onPressed: Navigator.of(context).pop,
                                  icon: const PhosphorIcon(
                                    PhosphorIconsBold.x,
                                    size: 22,
                                  ),
                                  style: IconButton.styleFrom(
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    padding: const EdgeInsets.all(10),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(100),
                                    ),
                                    backgroundColor: context.colors.listTileBackground.withValues(alpha: 0.5),
                                    foregroundColor: context.colors.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      ///
                      /// SUBTITLE
                      ///
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                        sliver: SliverToBoxAdapter(
                          child: Animate(
                            delay: BokunSpizeDurations.stateTransitionStagger * 2,
                            effects: const [
                              FadeEffect(
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOut,
                              ),
                              MoveEffect(
                                begin: Offset(0, 8),
                                end: Offset.zero,
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ],
                            child: Text(
                              'accountSubscriptionSubtitle'.tr(),
                              style: context.textStyles.sheetSubtitle,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 10),
                      ),

                      ///
                      /// UNLIMITED AI MEAL LOGGING
                      ///
                      PaywallListTile(
                        staggerOffset: 3,
                        onPressed: () {},
                        color: context.colors.protein,
                        icon: PhosphorIconsBold.sparkle,
                        title: 'paywallUnlimitedAIMealLoggingTitle'.tr(),
                        subtitle: 'paywallUnlimitedAIMealLoggingSubtitle'.tr(),
                      ),

                      ///
                      /// YESTERDAY'S OVERVIEW
                      ///
                      PaywallListTile(
                        staggerOffset: 4,
                        onPressed: () {},
                        color: context.colors.carbs,
                        icon: PhosphorIconsBold.chartLine,
                        title: 'paywallYesterdaysOverviewTitle'.tr(),
                        subtitle: 'paywallYesterdaysOverviewSubtitle'.tr(),
                      ),

                      ///
                      /// FULL WEIGHT & STEP HISTORY
                      ///
                      PaywallListTile(
                        staggerOffset: 5,
                        onPressed: () {},
                        color: context.colors.fat,
                        icon: PhosphorIconsBold.clockCounterClockwise,
                        title: 'paywallFullHistoryTitle'.tr(),
                        subtitle: 'paywallFullHistorySubtitle'.tr(),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 32),
                      ),

                      ///
                      /// SUBSCRIBE BUTTON
                      ///
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                        sliver: SliverToBoxAdapter(
                          child: Animate(
                            delay: BokunSpizeDurations.stateTransitionStagger * 6,
                            effects: const [
                              FadeEffect(
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOut,
                              ),
                              MoveEffect(
                                begin: Offset(0, 14),
                                end: Offset.zero,
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ],
                            child: animatePackageLoading(
                              isLoading: isPackageLoading,
                              child: ElevatedButton(
                                onPressed: onPressed(
                                  context,
                                  loadPackage: controller.loadPackage,
                                  purchasePackage: controller.purchasePackage,
                                  getFeedbackMessage: () => controller.value.feedbackMessage,
                                  billingActionsDisabled: billingActionsDisabled,
                                  showRetry: showRetry,
                                ),
                                style: ElevatedButton.styleFrom(
                                  elevation: 0,
                                  shape: const StadiumBorder(),
                                  textStyle: context.textStyles.mainButton,
                                  padding: const EdgeInsets.all(20),
                                  backgroundColor: buttonColor,
                                  foregroundColor: context.colors.buttonText,
                                  disabledBackgroundColor: buttonColor.withValues(alpha: 0.25),
                                  disabledForegroundColor: context.colors.buttonText.withValues(alpha: 0.75),
                                ),
                                child: Text(
                                  getButtonText(
                                    storeProduct: state.package?.storeProduct,
                                    packageStatus: state.packageStatus,
                                    showRetry: showRetry,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(
                        child: SizedBox(height: 24),
                      ),

                      ///
                      /// RESTORE PURCHASES
                      ///
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: marginHorizontal,
                          vertical: 8,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Animate(
                            delay: BokunSpizeDurations.stateTransitionStagger * 7,
                            effects: const [
                              FadeEffect(
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOut,
                              ),
                              MoveEffect(
                                begin: Offset(0, 14),
                                end: Offset.zero,
                                duration: BokunSpizeDurations.animation,
                                curve: Curves.easeOutCubic,
                              ),
                            ],
                            child: animatePackageLoading(
                              isLoading: isPackageLoading,
                              child: Text.rich(
                                TextSpan(
                                  text: 'paywallRestorePurchasesText'.tr(),
                                  children: [
                                    const WidgetSpan(
                                      child: SizedBox(width: 4),
                                    ),
                                    TextSpan(
                                      recognizer: restoreDisabled ? null : restorePurchasesRecognizer,
                                      text: 'paywallRestorePurchasesButton'.tr(),
                                      style: context.textStyles.inlineAction.copyWith(
                                        color: billingActionsDisabled ? restoreColor.withValues(alpha: 0.5) : restoreColor,
                                      ),
                                    ),
                                  ],
                                ),
                                style: context.textStyles.sheetSubtitle,
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ),

                      ///
                      /// BOTTOM SPACING
                      ///
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: getBottomSpacing(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              ///
              /// USED FOR ERROR SNACKBAR
              ///
              const Positioned.fill(
                child: IgnorePointer(
                  child: Scaffold(
                    backgroundColor: Colors.transparent,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
