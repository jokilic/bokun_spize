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

  /// Shows billing feedback and the actions available in each package state
  @override
  Widget build(BuildContext context) {
    final state = controller.value;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      sliver: SliverToBoxAdapter(
        child: Animate(
          delay: BokunSpizeDurations.stateTransitionStagger * 6,
          effects: BokunSpizeAnimatedSliverList.shortSlideEffects,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              switch (state.packageStatus) {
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
                PaywallPackageStatus.loading => const FilledButton(
                  onPressed: null,
                  // TODO: Localize
                  child: Text('Loading'),
                ),
                PaywallPackageStatus.success => FilledButton(
                  onPressed: state.isBilling
                      ? null
                      : () => closeOnBillingSuccess(
                          context,
                          action: controller.purchasePackage,
                        ),
                  // TODO: Localize
                  child: Text('Subscribe for ${state.package!.storeProduct.priceString}'),
                ),
              },
              if (state.packageStatus == PaywallPackageStatus.empty || state.packageStatus == PaywallPackageStatus.error)
                Center(
                  child: TextButton(
                    onPressed: state.isBilling ? null : controller.loadPackage,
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
