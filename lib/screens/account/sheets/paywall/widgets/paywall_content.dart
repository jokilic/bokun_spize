import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:watch_it/watch_it.dart';

import '../../../../../constants/constants.dart';
import '../../../../../constants/durations.dart';
import '../../../../../theme/extensions.dart';
import '../../../../../util/dependencies.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';
import '../paywall_controller.dart';
import 'paywall_empty.dart';
import 'paywall_error.dart';
import 'paywall_loading.dart';
import 'paywall_success.dart';

class PaywallContent extends WatchingWidget {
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

  /// Selects the plan state and keeps billing actions available across states
  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<PaywallController>();
    final state = watchIt<PaywallController>().value;
    final hasPlans = state.plansStatus == PaywallPlansStatus.success;

    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
      sliver: SliverMainAxisGroup(
        slivers: [
          if (hasPlans)
            PaywallSuccess(
              packages: state.packages,
              isBilling: state.isBilling,
            ),
          SliverToBoxAdapter(
            child: Animate(
              delay: BokunSpizeDurations.stateTransitionStagger * (hasPlans ? 7 : 6),
              effects: BokunSpizeAnimatedSliverList.shortSlideEffects,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.plansStatus == PaywallPlansStatus.loading) PaywallLoading(),
                  if (state.plansStatus == PaywallPlansStatus.empty) PaywallEmpty(),
                  if (state.plansStatus == PaywallPlansStatus.error) PaywallError(),
                  if (hasPlans) ...[
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: state.isBilling
                          ? null
                          : () => closeOnBillingSuccess(
                              context,
                              action: controller.purchaseSelectedPackage,
                            ),
                      child: Text('paywallSubscribe'.tr()),
                    ),
                  ],
                  if (state.plansStatus == PaywallPlansStatus.empty || state.plansStatus == PaywallPlansStatus.error)
                    Center(
                      child: TextButton(
                        onPressed: state.isBilling ? null : controller.loadPlans,
                        child: Text(
                          'tryAgain'.tr(),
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
                    child: Text('paywallRestorePurchases'.tr()),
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
                  if (state.feedbackKey case final key?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        key.tr(
                          args: [
                            'appName'.tr(),
                          ],
                        ),
                        style: context.textStyles.sheetSubtitle,
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
