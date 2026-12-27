import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../../constants/constants.dart';
import '../../../../../constants/durations.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';

class PaywallSuccess extends StatelessWidget {
  final Package package;

  const PaywallSuccess({
    required this.package,
  });

  /// Shows the localized store price with the billing interval when available
  String formatPrice(StoreProduct product) => switch (product.subscriptionPeriod) {
    // TODO: Localize
    'P1W' => '${product.priceString} per week',
    // TODO: Localize
    'P1M' => '${product.priceString} per month',
    // TODO: Localize
    'P2M' || 'P3M' || 'P6M' => '${product.priceString} every ${product.subscriptionPeriod!.substring(1, 2)} months',
    // TODO: Localize
    'P1Y' => '${product.priceString} per year',
    _ => product.priceString,
  };

  /// Displays the Bite+ store title and recurring price
  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
    sliver: SliverToBoxAdapter(
      child: Animate(
        delay: BokunSpizeDurations.stateTransitionStagger * 6,
        effects: BokunSpizeAnimatedSliverList.shortSlideEffects,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(package.storeProduct.title),
          subtitle: Text(formatPrice(package.storeProduct)),
        ),
      ),
    ),
  );
}
