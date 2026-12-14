import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../theme/extensions.dart';
import '../../../../util/dependencies.dart';
import 'paywall_controller.dart';
import 'paywall_empty.dart';
import 'paywall_error.dart';
import 'paywall_loading.dart';
import 'paywall_success.dart';

class PaywallContent extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final controller = getIt.get<PaywallController>();

    return ValueListenableBuilder<PaywallState>(
      valueListenable: controller,
      builder: (context, state, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          switch (state.plansStatus) {
            PaywallPlansStatus.loading => PaywallLoading(),
            PaywallPlansStatus.empty => PaywallEmpty(),
            PaywallPlansStatus.error => PaywallError(),
            PaywallPlansStatus.success => PaywallSuccess(
              packages: state.packages,
              selectedPackage: controller.selectedPackage!,
              isBilling: state.isBilling,
              onPackageChanged: controller.selectPackage,
              onSubscribe: () => closeOnBillingSuccess(
                context,
                action: controller.purchaseSelectedPackage,
              ),
            ),
          },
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
    );
  }
}
