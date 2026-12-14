import 'package:easy_localization/easy_localization.dart';
import 'package:material_ui/material_ui.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../../../util/price.dart';

class PaywallSuccess extends StatelessWidget {
  final List<Package> packages;
  final Package selectedPackage;
  final bool isBilling;
  final ValueChanged<String?> onPackageChanged;
  final VoidCallback onSubscribe;

  const PaywallSuccess({
    required this.packages,
    required this.selectedPackage,
    required this.isBilling,
    required this.onPackageChanged,
    required this.onSubscribe,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      RadioGroup<String>(
        groupValue: selectedPackage.identifier,
        onChanged: onPackageChanged,
        child: Column(
          children: [
            for (final package in packages)
              RadioListTile<String>(
                value: package.identifier,
                enabled: !isBilling,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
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
      const SizedBox(height: 12),
      FilledButton(
        onPressed: isBilling ? null : onSubscribe,
        child: Text(
          'paywallSubscribe'.tr(),
        ),
      ),
    ],
  );
}
