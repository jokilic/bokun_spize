import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../models/plus_offer.dart';
import '../../../../services/subscriptions_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/document.dart';
import '../../../../util/haptics.dart';
import '../../../../util/snackbars.dart';
import '../../../../util/spacing.dart';
import '../../../../util/typedefs.dart';
import '../../../../widgets/animated_sheet_scroll_view.dart';
import 'paywall_controller.dart';
import 'widgets/paywall_list_tile.dart';

class PaywallSheet extends WatchingStatefulWidget {
  final PaywallSource source;

  const PaywallSheet({required this.source});

  @override
  State<PaywallSheet> createState() => PaywallSheetState();
}

class PaywallSheetState extends State<PaywallSheet> {
  late final PaywallController controller;

  final restorePurchasesRecognizer = TapGestureRecognizer();
  final subscriptionSettingsRecognizer = TapGestureRecognizer();

  @override
  void initState() {
    super.initState();

    controller = PaywallController(
      source: widget.source,
      subscriptions: getIt.get<SubscriptionsService>(),
    )..init();

    subscriptionSettingsRecognizer.onTap = () => withLightImpact(
      () => controller.launchManagement(
        {controller.platformSubscriptionsUrl},
      ),
    );
  }

  @override
  void dispose() {
    restorePurchasesRecognizer.dispose();
    subscriptionSettingsRecognizer.dispose();
    controller.dispose();

    super.dispose();
  }

  /// Closes the sheet on activation or shows billing feedback once per action
  Future<void> handleBillingAction(
    BuildContext context, {
    required Future<PaywallBillingResult> Function() action,
  }) async {
    withLightImpact();

    /// Trigger passed `action`
    final result = await action();

    /// Sheet isn't mounted anymore, don't do anything
    if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) {
      return;
    }

    /// Dismiss the sheet when access is active
    if (result.isActive) {
      Navigator.of(context).pop(true);
      return;
    }

    /// Show feedback for this action only
    if (result.feedback case final feedback?) {
      showSnackbar(
        context,
        icon: PhosphorIconsBold.info,
        text: switch (feedback) {
          PaywallFeedback.managementFailed => 'paywallManageUnavailable'.tr(),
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

  /// Show the package status or unlock action
  String getButtonText({
    required PlusOffer? offer,
    required PaywallPackageStatus packageStatus,
  }) {
    switch (packageStatus) {
      case PaywallPackageStatus.error:
      case PaywallPackageStatus.empty:
        return 'tryAgain'.tr();
      case PaywallPackageStatus.loading:
        return 'paywallUnlockButtonLoading'.tr();
      case PaywallPackageStatus.success:
        break;
    }

    if (offer == null) {
      return 'paywallUnlockButtonLoading'.tr();
    }

    return 'paywallUnlockButton'.tr(
      args: ['appName'.tr()],
    );
  }

  /// Bold the value inserted at each {} in the localized discount text
  TextSpan discountText(String template, String value) {
    final parts = template.split('{}');

    return TextSpan(
      text: parts.first,
      children: [
        for (final suffix in parts.skip(1)) ...[
          TextSpan(
            text: value,
            style: context.textStyles.infoCardDescription.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(
            text: suffix,
          ),
        ],
      ],
      style: context.textStyles.infoCardDescription,
    );
  }

  /// Keep the single-month offer wording separate from numeric forms such as 21 months
  TextSpan discountDuration(int months, String languageCode) {
    if (months == 1) {
      return discountText(
        'paywallFirstMonth'.tr(),
        'paywallFirstMonthPhrase'.tr(),
      );
    }

    final key = Intl.pluralLogic(
      months,
      locale: languageCode,
      one: 'paywallFirstMonthsOne',
      few: 'paywallFirstMonthsFew',
      other: 'paywallFirstMonths',
    );

    return discountText(
      key.tr(),
      '${key}Phrase'.tr(
        args: [months.toString()],
      ),
    );
  }

  /// Display the promotional text
  Widget promotionalDetails({
    required String emoji,
    required String text,
  }) => Column(
    children: [
      ///
      /// EMOJI
      ///
      if (emoji.isNotEmpty) ...[
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            emoji,
            style: const TextStyle(
              inherit: false,
              fontSize: 40,
            ),
            maxLines: 1,
            softWrap: false,
          ),
        ),
        const SizedBox(height: 12),
      ],

      ///
      /// TITLE
      ///
      Text(
        text,
        style: context.textStyles.mainButton.copyWith(
          color: context.colors.protein,
        ),
        textAlign: TextAlign.center,
      ),
    ],
  );

  /// Display the store price and its billing period above the unlock button
  Widget priceDetails(
    BuildContext context, {
    required String price,
    required TextSpan duration,
  }) => Column(
    children: [
      ///
      /// PRICE
      ///
      Text(
        price,
        style: context.textStyles.priceTitle,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 6),

      ///
      /// DURATION
      ///
      Text.rich(
        duration,
        style: context.textStyles.infoCardDescription,
        textAlign: TextAlign.center,
      ),
    ],
  );

  /// Show available campaign metadata above either price
  Widget offerDetails(
    BuildContext context, {
    required PlusOffer offer,
  }) {
    final discount = offer.discount;
    final emoji = offer.campaignEmoji;
    final label = offer.campaignLabel(
      context.locale.languageCode,
    );

    return Column(
      children: [
        ///
        /// EMOJI
        ///
        if (emoji.isNotEmpty) ...[
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              emoji,
              style: const TextStyle(
                inherit: false,
                fontSize: 40,
              ),
              maxLines: 1,
              softWrap: false,
            ),
          ),
          const SizedBox(height: 12),
        ],

        ///
        /// CAMPAIGN TITLE
        ///
        if (label.isNotEmpty) ...[
          Text(
            label,
            style: context.textStyles.metricEditorUnit.copyWith(
              color: context.colors.protein,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
        ],
        if (discount != null)
          discountDetails(
            context,
            discount: discount,
          )
        else
          priceDetails(
            context,
            price: offer.package.storeProduct.priceString,
            duration: TextSpan(
              text: 'paywallPerMonth'.tr(),
            ),
          ),
      ],
    );
  }

  /// Show the introductory payment and renewal terms together before checkout
  Widget discountDetails(
    BuildContext context, {
    required MonthlyDiscount discount,
  }) {
    final duration = discountDuration(
      discount.months,
      context.locale.languageCode,
    );

    return Column(
      children: [
        ///
        /// REGULAR PRICE
        ///
        Text(
          discount.regularPrice,
          style: context.textStyles.metricEditorUnit.copyWith(
            decoration: TextDecoration.lineThrough,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),

        ///
        /// DISCOUNTED PRICE
        ///
        priceDetails(
          context,
          price: discount.discountedPrice,
          duration: duration,
        ),
        const SizedBox(height: 4),

        ///
        /// DISCOUNT RENEWAL
        ///
        Text.rich(
          discountText(
            'paywallDiscountRenewal'.tr(),
            'paywallDiscountRenewalPhrase'.tr(
              args: [discount.regularPrice],
            ),
          ),
          style: context.textStyles.infoCardDescription,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = watch(controller).value;

    final (:accountRevision, :subscriptionStatus, :plus, :currentOffer) = watchPropertyValue(
      (service) => (
        accountRevision: service.accountRevision,
        subscriptionStatus: service.currentStatus,
        plus: service.value.plus,
        currentOffer: service.currentOffer,
      ),
      target: controller.subscriptions,
    );

    final isSubscribed = subscriptionStatus == SubscriptionStatus.subscribed;
    final isFree = subscriptionStatus == SubscriptionStatus.free;
    final isPromotional = controller.isPromotional;

    final billingDate = plus?.formattedBillingDate(
      locale: context.locale.languageCode,
    );
    final billingParts = (plus?.willRenew == true ? 'paywallRenewsOn' : 'paywallAccessEndsOn').tr().split('{date}');

    final subtitle = switch (subscriptionStatus) {
      SubscriptionStatus.free => 'accountSubscriptionSubtitle'.tr(),
      SubscriptionStatus.subscribed => 'accountSubscriptionActive'.tr(),
      SubscriptionStatus.unknown => 'paywallUnlockButtonLoading'.tr(),
      SubscriptionStatus.unavailable => 'subscriptionCheckUnavailable'.tr(),
    };

    final packageStatus = state.packageStatus;
    final isPackageLoading = packageStatus == PaywallPackageStatus.loading;
    final canRetry = isFree && (packageStatus == PaywallPackageStatus.error || packageStatus == PaywallPackageStatus.empty);

    /// Hide unconfirmed pricing when the refresh fails
    final offer = canRetry ? null : currentOffer;
    final showDisclosure = offer != null;
    final showSubscriptionText = showDisclosure || (isSubscribed && billingDate != null);

    final buttonColor = canRetry ? context.colors.delete : context.colors.protein;

    final actionDisabled = state.isBillingInProgress || (isFree && isPackageLoading) || isPromotional;

    // Let each translation position the tappable store name and its surrounding spaces
    final store = defaultTargetPlatform == TargetPlatform.iOS ? 'appStore'.tr() : 'googlePlay'.tr();
    final cancellationParts = 'paywallSubscriptionText2'.tr().split('{store}');

    return ScaffoldMessenger(
      child: Builder(
        builder: (context) {
          restorePurchasesRecognizer.onTap = () => handleBillingAction(
            context,
            action: controller.restorePurchases,
          );

          var animationStep = 6;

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
                                  onPressed: () => Navigator.of(context).pop(),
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
                              subtitle,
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

                      ///
                      /// PRICE, MAIN BUTTON & TEXT
                      ///
                      if (isFree || isSubscribed) ...[
                        ///
                        /// PRICE
                        ///
                        if (offer != null) ...[
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: offer.discount != null ? 4 : 16,
                            ),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                            sliver: SliverToBoxAdapter(
                              child: Animate(
                                delay: BokunSpizeDurations.stateTransitionStagger * animationStep++,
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
                                child: offerDetails(
                                  context,
                                  offer: offer,
                                ),
                              ),
                            ),
                          ),
                        ],

                        ///
                        /// MAIN BUTTON
                        ///
                        const SliverToBoxAdapter(
                          child: SizedBox(height: 20),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                          sliver: SliverToBoxAdapter(
                            child: Animate(
                              delay: BokunSpizeDurations.stateTransitionStagger * animationStep++,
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
                                isLoading: isFree && isPackageLoading,
                                child:
                                    ///
                                    /// PROMOTIONAL TEXT
                                    ///
                                    isPromotional
                                    ? promotionalDetails(
                                        emoji: '🎁',
                                        text: 'paywallPromotionalSubscription'.tr(),
                                      )
                                    :
                                      ///
                                      /// BUTTON
                                      ///
                                      ElevatedButton(
                                        onPressed: actionDisabled
                                            ? null
                                            : canRetry
                                            ? () => withLightImpact(
                                                () => controller.loadPackage(
                                                  retry: true,
                                                ),
                                              )
                                            : () => handleBillingAction(
                                                context,
                                                action: isSubscribed
                                                    ? () => controller.openManagement(
                                                        revision: accountRevision,
                                                      )
                                                    : controller.purchasePackage,
                                              ),
                                        style: ElevatedButton.styleFrom(
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(32),
                                          ),
                                          textStyle: context.textStyles.mainButton,
                                          padding: const EdgeInsets.all(20),
                                          backgroundColor: buttonColor,
                                          foregroundColor: context.colors.buttonText,
                                          disabledBackgroundColor: buttonColor.withValues(alpha: 0.25),
                                          disabledForegroundColor: context.colors.buttonText.withValues(alpha: 0.75),
                                        ),
                                        child: Text(
                                          isSubscribed
                                              ? 'paywallManage'.tr()
                                              : getButtonText(
                                                  offer: offer,
                                                  packageStatus: packageStatus,
                                                ),
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),

                        ///
                        /// SUBSCRIPTION TEXT
                        ///
                        if (showSubscriptionText) ...[
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 24),
                          ),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
                            sliver: SliverToBoxAdapter(
                              child: Animate(
                                delay: BokunSpizeDurations.stateTransitionStagger * animationStep++,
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
                                child: isSubscribed && billingDate != null
                                    ? Text.rich(
                                        TextSpan(
                                          text: billingParts.first,
                                          children: [
                                            for (final suffix in billingParts.skip(1)) ...[
                                              TextSpan(
                                                text: billingDate,
                                                style: context.textStyles.appVersion.copyWith(
                                                  color: context.colors.protein,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              TextSpan(
                                                text: suffix,
                                              ),
                                            ],
                                          ],
                                        ),
                                        style: context.textStyles.appVersion,
                                        textAlign: TextAlign.center,
                                      )
                                    : Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'paywallSubscriptionText1'.tr(),
                                            style: context.textStyles.appVersion,
                                          ),
                                          const SizedBox(height: 8),
                                          Text.rich(
                                            TextSpan(
                                              text: cancellationParts.first,
                                              children: [
                                                for (final suffix in cancellationParts.skip(1)) ...[
                                                  TextSpan(
                                                    recognizer: subscriptionSettingsRecognizer,
                                                    text: store,
                                                    style: context.textStyles.appVersion.copyWith(
                                                      color: context.colors.protein,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                  TextSpan(
                                                    text: suffix,
                                                  ),
                                                ],
                                              ],
                                            ),
                                            style: context.textStyles.appVersion,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'paywallSubscriptionText3'.tr(),
                                            style: context.textStyles.appVersion,
                                          ),
                                        ],
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ],

                      ///
                      /// RESTORE PURCHASES
                      ///
                      if (isFree) ...[
                        const SliverToBoxAdapter(
                          child: SizedBox(height: 16),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: marginHorizontal,
                            vertical: 8,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Animate(
                              delay: BokunSpizeDurations.stateTransitionStagger * animationStep++,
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
                                  text: 'paywallRestorePurchasesText'.tr(),
                                  children: [
                                    const WidgetSpan(
                                      child: SizedBox(width: 4),
                                    ),
                                    TextSpan(
                                      recognizer: state.isBillingInProgress ? null : restorePurchasesRecognizer,
                                      text: 'paywallRestorePurchasesButton'.tr(),
                                      style: context.textStyles.inlineAction.copyWith(
                                        color: context.colors.protein,
                                      ),
                                    ),
                                  ],
                                ),
                                style: context.textStyles.sheetSubtitle.copyWith(
                                  color: context.colors.text.withValues(alpha: 0.7),
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ),
                      ],

                      ///
                      /// TERMS AND CONDITIONS & PRIVACY POLICY
                      ///
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: isFree ? 4 : 8,
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: marginHorizontal,
                          vertical: 8,
                        ),
                        sliver: SliverToBoxAdapter(
                          child: Animate(
                            delay: BokunSpizeDurations.stateTransitionStagger * animationStep,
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
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                ///
                                /// TERMS & CONDITIONS
                                ///
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        alignment: Alignment.centerRight,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        textStyle: context.textStyles.sheetSubtitle,
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.all(4),
                                        backgroundColor: Colors.transparent,
                                        foregroundColor: context.colors.text.withValues(alpha: 0.7),
                                        disabledBackgroundColor: Colors.transparent,
                                        disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
                                      ),
                                      onPressed: () => openDocument(
                                        context,
                                        file: 'terms_and_conditions.md',
                                        croatianAnchor: 'uvjeti-korištenja',
                                      ),
                                      child: Text(
                                        'termsAndConditions'.tr(),
                                        textAlign: TextAlign.right,
                                      ),
                                    ),
                                  ),
                                ),

                                ///
                                /// ICON
                                ///
                                PhosphorIcon(
                                  PhosphorIconsBold.dotOutline,
                                  size: 16,
                                  color: context.colors.text.withValues(alpha: 0.7),
                                ),

                                ///
                                /// PRIVACY POLICY
                                ///
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: TextButton(
                                      style: TextButton.styleFrom(
                                        alignment: Alignment.centerLeft,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        textStyle: context.textStyles.sheetSubtitle,
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        padding: const EdgeInsets.all(4),
                                        backgroundColor: Colors.transparent,
                                        foregroundColor: context.colors.text.withValues(alpha: 0.7),
                                        disabledBackgroundColor: Colors.transparent,
                                        disabledForegroundColor: context.colors.text.withValues(alpha: 0.5),
                                      ),
                                      onPressed: () => openDocument(
                                        context,
                                        file: 'privacy_policy.md',
                                        croatianAnchor: 'pravila-privatnosti',
                                      ),
                                      child: Text(
                                        'privacyPolicy'.tr(),
                                        textAlign: TextAlign.left,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
