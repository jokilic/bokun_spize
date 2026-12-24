import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../../constants/constants.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';

class PaywallSuccess extends StatelessWidget {
  final List<Package> packages;
  final bool isBilling;

  const PaywallSuccess({
    required this.packages,
    required this.isBilling,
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

  /// Shows selectable plans and their localized prices
  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: marginHorizontal),
    sliver: BokunSpizeAnimatedSliverList(
      itemCount: packages.length,
      staggerOffset: 6,
      itemKey: (index) => ValueKey(packages[index].identifier),
      itemBuilder: (context, index) {
        final package = packages[index];

        return RadioListTile<String>(
          value: package.identifier,
          enabled: !isBilling,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          title: Text(package.storeProduct.title),
          subtitle: Text(formatPrice(package.storeProduct)),
        );
      },
    ),
  );
}
