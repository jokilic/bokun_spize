import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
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
        text: switch (feedback) {
          // TODO: Localize
          PaywallFeedback.purchaseInactive => "Bite+ isn't active yet. Try restoring purchases.",
          // TODO: Localize
          PaywallFeedback.purchaseFailed => "Couldn't complete the purchase. Try again.",
          // TODO: Localize
          PaywallFeedback.noPurchasesToRestore => 'No active Bite+ subscription was found.',
          // TODO: Localize
          PaywallFeedback.restoreFailed => "Couldn't restore purchases. Try again.",
          // TODO: Localize
          PaywallFeedback.purchasePending => 'Your payment is pending.',
        },
        icon: PhosphorIconsBold.info,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<PaywallController>();
    final state = watchIt<PaywallController>().value;

    final packageStatus = state.packageStatus;
    final isBillingInProgress = state.isBillingInProgress;
    final product = state.package?.storeProduct;

    final packagePricePerMonth = product?.pricePerMonth;
    final packagePriceCurrency = product?.currencyCode;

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
                              // TODO: Localize
                              'Unlock the full experience',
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
                        // TODO: Localize
                        title: 'Unlimited AI meal logging',
                        // TODO: Localize
                        subtitle: 'Log meals with AI, break down ingredients & track nutrition',
                      ),

                      ///
                      /// YESTERDAY'S OVERVIEW
                      ///
                      PaywallListTile(
                        staggerOffset: 4,
                        onPressed: () {},
                        color: context.colors.carbs,
                        icon: PhosphorIconsBold.chartLine,
                        // TODO: Localize
                        title: 'Yesterday’s overview',
                        // TODO: Localize
                        subtitle: 'Review yesterday’s meals & nutrition with a tip for today',
                      ),

                      ///
                      /// FULL WEIGHT & STEP HISTORY
                      ///
                      PaywallListTile(
                        staggerOffset: 5,
                        onPressed: () {},
                        color: context.colors.fat,
                        icon: PhosphorIconsBold.clockCounterClockwise,
                        // TODO: Localize
                        title: 'Full weight & step history',
                        // TODO: Localize
                        subtitle: 'See weight & step records beyond the past week',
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
                            child: switch (packageStatus) {
                              // TODO: Localize
                              PaywallPackageStatus.empty => Text(
                                'Bite+ is currently unavailable.',
                                style: context.textStyles.sheetSubtitle,
                                textAlign: TextAlign.center,
                              ),
                              // TODO: Localize
                              PaywallPackageStatus.error => Text(
                                "Couldn't load Bite+. Please try again.",
                                style: context.textStyles.sheetSubtitle,
                                textAlign: TextAlign.center,
                              ),
                              PaywallPackageStatus.loading || PaywallPackageStatus.success => ElevatedButton(
                                onPressed: isBillingInProgress || packageStatus == PaywallPackageStatus.loading
                                    ? null
                                    : () => handleBillingAction(
                                        context,
                                        action: controller.purchasePackage,
                                        getFeedbackMessage: () => controller.value.feedbackMessage,
                                      ),
                                style: ElevatedButton.styleFrom(
                                  elevation: 0,
                                  shape: const StadiumBorder(),
                                  textStyle: context.textStyles.mainButton,
                                  padding: const EdgeInsets.all(20),
                                  backgroundColor: context.colors.protein,
                                  foregroundColor: context.colors.buttonText,
                                  disabledBackgroundColor: context.colors.protein.withValues(alpha: 0.25),
                                  disabledForegroundColor: context.colors.buttonText.withValues(alpha: 0.75),
                                ),
                                child: Text(
                                  // TODO: Localize
                                  packageStatus != PaywallPackageStatus.loading && packagePricePerMonth != null && packagePriceCurrency != null
                                      ? 'Unlock for $packagePricePerMonth $packagePriceCurrency / month'
                                      : 'Loadinggg',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            },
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
                            child: Text.rich(
                              TextSpan(
                                // TODO: Localize
                                text: 'Already subscribed?',
                                children: [
                                  const WidgetSpan(
                                    child: SizedBox(width: 4),
                                  ),
                                  TextSpan(
                                    recognizer: isBillingInProgress ? null : restorePurchasesRecognizer,
                                    // TODO: Localize
                                    text: 'Restore purchases',
                                    style: context.textStyles.inlineAction.copyWith(
                                      color: isBillingInProgress ? context.colors.protein.withValues(alpha: 0.5) : context.colors.protein,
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
