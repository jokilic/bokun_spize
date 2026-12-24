import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../constants/constants.dart';
import '../../../../../constants/durations.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import '../paywall_controller.dart';

class PaywallActions extends StatelessWidget {
  final PaywallController controller;

  const PaywallActions({
    required this.controller,
  });

  /// Closes the current sheet after purchase or restore activates access
  Future<void> closeOnBillingSuccess(
    BuildContext context, {
    required Future<bool> Function() action,
  }) async {
    final isActive = await action();

    if (isActive && context.mounted && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(true);
    }
  }

  /// Shows billing feedback and the actions available in the current plan state
  @override
  Widget build(BuildContext context) {
    final state = controller.value;
    final hasPlans = state.plansStatus == PaywallPlansStatus.success;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      sliver: SliverToBoxAdapter(
        child: Animate(
          delay: BokunSpizeDurations.stateTransitionStagger * (hasPlans ? 6 + state.packages.length : 7),
          effects: BokunSpizeAnimatedSliverList.shortSlideEffects,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasPlans) ...[
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: state.isBilling
                      ? null
                      : () => closeOnBillingSuccess(
                          context,
                          action: controller.purchaseSelectedPackage,
                        ),
                  // TODO: Localize
                  child: const Text('Subscribe'),
                ),
              ],
              if (state.plansStatus == PaywallPlansStatus.empty || state.plansStatus == PaywallPlansStatus.error)
                Center(
                  child: TextButton(
                    onPressed: state.isBilling ? null : controller.loadPlans,
                    child: const Text(
                      // TODO: Localize
                      'Try again',
                    ),
                  ),
                ),
              TextButton(
                onPressed: state.isBilling
                    ? null
                    : () => closeOnBillingSuccess(
                        context,
                        action: controller.restorePurchases,
                      ),
                // TODO: Localize
                child: const Text('Restore purchases'),
              ),
              if (state.isBilling)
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
              if (state.feedback case final feedback?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    switch (feedback) {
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
                    style: context.textStyles.sheetSubtitle,
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
