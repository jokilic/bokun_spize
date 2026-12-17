import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../../util/price.dart';
import '../../../../../widgets/bokun_spize_animated_sliver_list.dart';

class PaywallSuccess extends StatelessWidget {
  final List<Package> packages;
  final bool isBilling;

  const PaywallSuccess({
    required this.packages,
    required this.isBilling,
  });

  @override
  Widget build(BuildContext context) => BokunSpizeAnimatedSliverList(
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
  );
}
