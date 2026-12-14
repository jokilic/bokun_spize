import 'package:easy_localization/easy_localization.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Shows the localized store price with the billing interval when available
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
