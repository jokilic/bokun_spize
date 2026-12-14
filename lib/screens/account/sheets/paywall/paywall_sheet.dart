import 'package:easy_localization/easy_localization.dart';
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
import '../../../../util/spacing.dart';
import 'widgets/paywall_sheet_list_tile.dart';

// TODO: Update staggered animations like in other screens / sheets

class PaywallSheet extends WatchingStatefulWidget {
  @override
  State<PaywallSheet> createState() => _PaywallSheetState();
}

class _PaywallSheetState extends State<PaywallSheet> {
  final subscriptions = getIt.get<SubscriptionsService>();
  late Future<List<Package>> packages = subscriptions.getAvailablePackages();
  String? selectedPackageId;
  String? feedbackKey;
  bool isBilling = false;

  /// Runs checkout or restore once and closes the sheet when the subscription is active
  Future<void> runBillingAction(
    Future<SubscriptionPurchaseResult> Function() action, {
    required String inactiveKey,
    required String failureKey,
  }) async {
    if (isBilling) {
      return;
    }

    setState(() {
      isBilling = true;
      feedbackKey = null;
    });

    try {
      final result = await action();
      if (!mounted) {
        return;
      }

      if (result == SubscriptionPurchaseResult.subscriptionActive && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(true);
        return;
      }

      setState(() {
        feedbackKey = switch (result) {
          SubscriptionPurchaseResult.subscriptionActive => null,
          SubscriptionPurchaseResult.subscriptionInactive => inactiveKey,
          SubscriptionPurchaseResult.cancelled => null,
          SubscriptionPurchaseResult.pending => 'paywallPurchasePending',
        };
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => feedbackKey = failureKey,
        );
      }
    } finally {
      if (mounted) {
        setState(
          () => isBilling = false,
        );
      }
    }
  }

  /// Shows the localized store price with the billing interval when one is available
  String formatPrice(StoreProduct product) => switch (product.subscriptionPeriod) {
    'P1W' => 'paywallPriceWeekly'.tr(
      args: [product.priceString],
    ),
    'P1M' => 'paywallPriceMonthly'.tr(
      args: [product.priceString],
    ),
    'P2M' || 'P3M' || 'P6M' => 'paywallPriceMultipleMonths'.tr(
      args: [
        product.priceString,
        product.subscriptionPeriod!.substring(1, 2),
      ],
    ),
    'P1Y' => 'paywallPriceYearly'.tr(
      args: [product.priceString],
    ),
    _ => product.priceString,
  };

  /// Shows the available plans with a single selection and the matching checkout button
  Widget buildPlans(BuildContext context, AsyncSnapshot<List<Package>> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }

    final availablePackages = snapshot.data ?? const <Package>[];

    if (availablePackages.isEmpty) {
      return Column(
        children: [
          Text(
            (snapshot.hasError ? 'paywallPlansLoadFailed' : 'paywallNoPlans').tr(),
            textAlign: TextAlign.center,
          ),
          TextButton(
            onPressed: isBilling
                ? null
                : () => setState(
                    () => packages = subscriptions.getAvailablePackages(),
                  ),
            child: Text(
              'tryAgain'.tr(),
            ),
          ),
        ],
      );
    }

    final selectedPackage =
        availablePackages
            .where(
              (package) => package.identifier == selectedPackageId,
            )
            .firstOrNull ??
        availablePackages.first;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RadioGroup<String>(
          groupValue: selectedPackage.identifier,
          onChanged: (identifier) => setState(() => selectedPackageId = identifier),
          child: Column(
            children: [
              for (final package in availablePackages)
                RadioListTile<String>(
                  value: package.identifier,
                  enabled: !isBilling,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 4,
                  ),
                  title: Text(
                    package.storeProduct.title,
                  ),
                  subtitle: Text(
                    formatPrice(
                      package.storeProduct,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(
          height: 12,
        ),
        FilledButton(
          onPressed: isBilling
              ? null
              : () => runBillingAction(
                  () => subscriptions.purchasePackage(selectedPackage),
                  inactiveKey: 'paywallPurchaseInactive',
                  failureKey: 'paywallPurchaseFailed',
                ),
          child: Text(
            'paywallSubscribe'.tr(),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final subscriptions = watchIt<SubscriptionsService>();

    final isPlus = subscriptions.value.status == SubscriptionStatus.subscribed;

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: CustomScrollView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(),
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
                    // TODO
                    'Oključaj dodatne mogućnosti',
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
            /// UNLIMITED RICH MEALS
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 5,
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
                  child: PaywallSheetListTile(
                    onPressed: () {},
                    color: context.colors.protein,
                    icon: PhosphorIconsBold.sparkle,
                    // TODO
                    title: 'Unlimited rich meals',
                    // TODO
                    subtitle: 'AI-powered meal logging, automatic ingredient breakdown & nutrition tracking',
                  ),
                ),
              ),
            ),

            ///
            /// REVIEW PREVIOUS DAY
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 5,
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
                  child: PaywallSheetListTile(
                    onPressed: () {},
                    color: context.colors.carbs,
                    icon: PhosphorIconsBold.chartLine,
                    // TODO
                    title: 'Overview of yesterday',
                    // TODO
                    subtitle: "Daily summary of yesterday's meals & nutrition, with a helpful advice for the next day",
                  ),
                ),
              ),
            ),

            ///
            /// FULL WALKS DATA
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 5,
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
                  child: PaywallSheetListTile(
                    onPressed: () {},
                    color: context.colors.fat,
                    icon: PhosphorIconsBold.clockCounterClockwise,
                    // TODO
                    title: 'Full weights & step history',
                    // TODO
                    subtitle: 'Go beyond the week, see all your recorded weights & step history',
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 16),
            ),

            ///
            /// YOUR PLAN TITLE
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 1,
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
                    // TODO
                    'Tvoj trenutni plan',
                    style: context.textStyles.sectionTitle,
                  ),
                ),
              ),
            ),

            ///
            /// FREE PLAN
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
              sliver: SliverToBoxAdapter(
                child: Animate(
                  delay: BokunSpizeDurations.stateTransitionStagger * 5,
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
                  child: PaywallSheetListTile(
                    onPressed: () {},
                    color: context.colors.text.withValues(alpha: 0.3),
                    icon: PhosphorIconsBold.info,
                    // TODO
                    title: 'Free plan',
                    // TODO
                    subtitle: '3 AI meals per week',
                  ),
                ),
              ),
            ),

            ///
            /// SUBSCRIPTION ACTIONS
            ///
            SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: marginHorizontal,
                vertical: 8,
              ),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FutureBuilder<List<Package>>(
                        future: packages,
                        builder: buildPlans,
                      ),
                      TextButton(
                        onPressed: isBilling
                            ? null
                            : () => runBillingAction(
                                () async =>
                                    await subscriptions.restorePurchases() ? SubscriptionPurchaseResult.subscriptionActive : SubscriptionPurchaseResult.subscriptionInactive,
                                inactiveKey: 'paywallNoPurchasesToRestore',
                                failureKey: 'paywallRestoreFailed',
                              ),
                        child: Text(
                          'paywallRestorePurchases'.tr(),
                        ),
                      ),
                      if (isBilling)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                          ),
                        ),
                      if (feedbackKey case final key?)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            key.tr(
                              args: ['appName'.tr()],
                            ),
                            style: context.textStyles.sheetSubtitle,
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: SizedBox(height: 10),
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
    );
  }
}
