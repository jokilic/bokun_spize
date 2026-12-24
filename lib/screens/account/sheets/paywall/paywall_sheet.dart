import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../constants/constants.dart';
import '../../../../constants/durations.dart';
import '../../../../services/subscriptions_service.dart';
import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import '../../../../util/spacing.dart';
import '../../../../widgets/animated_sheet_scroll_view.dart';
import 'paywall_controller.dart';
import 'widgets/paywall_actions.dart';
import 'widgets/paywall_empty.dart';
import 'widgets/paywall_error.dart';
import 'widgets/paywall_list_tile.dart';
import 'widgets/paywall_loading.dart';
import 'widgets/paywall_success.dart';

class PaywallSheet extends WatchingStatefulWidget {
  @override
  State<PaywallSheet> createState() => PaywallSheetState();
}

class PaywallSheetState extends State<PaywallSheet> {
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
    unRegisterIfNotDisposed<PaywallController>();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = watchIt<PaywallController>();
    final state = controller.value;

    return ClipRRect(
      borderRadius: BorderRadius.circular(listTileRadius),
      child: ColoredBox(
        color: context.colors.scaffoldBackground,
        child: RadioGroup<String>(
          groupValue: controller.selectedPackage?.identifier,
          onChanged: controller.selectPackage,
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
                            // TODO: Localize
                            'Bite+',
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
                      'Unlock more features',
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
                child: SizedBox(height: 16),
              ),

              ///
              /// SUBSCRIPTION PLANS
              ///
              switch (state.plansStatus) {
                PaywallPlansStatus.success => PaywallSuccess(
                  packages: state.packages,
                  isBilling: state.isBilling,
                ),
                PaywallPlansStatus.loading => PaywallLoading(),
                PaywallPlansStatus.error => PaywallError(),
                PaywallPlansStatus.empty => PaywallEmpty(),
              },

              ///
              /// ACTIONS
              ///
              PaywallActions(
                controller: controller,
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
    );
  }
}
