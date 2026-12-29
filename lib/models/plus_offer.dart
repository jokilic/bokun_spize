import 'package:purchases_flutter/purchases_flutter.dart';

import 'localized_value.dart';

/// Keep the store checkout selection and its displayed terms together
class PlusOffer {
  final Package package;
  final MonthlyDiscount? discount;

  /// Use the package's default Play option for both pricing and checkout
  const PlusOffer({
    required this.package,
    required this.discount,
  });

  /// Return the displayed first payment in currency units, including a monthly discount
  double get checkoutPrice {
    final product = package.storeProduct;

    if (discount == null) {
      return product.price;
    }

    final option = product.defaultOption;
    if (option == null) {
      return product.introductoryPrice?.price ?? product.price;
    }

    final micros = option.pricingPhases.firstOrNull?.price.amountMicros;
    return micros == null ? product.price : micros / 1000000;
  }

  /// Apple applies eligible introductory pricing during package checkout
  PurchaseParams get purchaseParams {
    final option = package.storeProduct.defaultOption;
    return option == null ? PurchaseParams.package(package) : PurchaseParams.subscriptionOption(option);
  }

  /// Resolve only paid monthly offers followed by regular monthly billing
  factory PlusOffer.fromOffering({
    required Offering offering,
    required Package package,
    required bool appleEligible,
  }) {
    final product = package.storeProduct;
    final option = product.defaultOption;
    final intro = product.introductoryPrice;

    if (option != null && option.pricingPhases.length == 2) {
      final phase = option.pricingPhases.first;
      final renewal = option.pricingPhases.last;

      if (renewal.recurrenceMode == RecurrenceMode.infiniteRecurring &&
          phase.billingPeriod?.iso8601 == 'P1M' &&
          renewal.billingPeriod?.iso8601 == 'P1M' &&
          phase.price.currencyCode == renewal.price.currencyCode) {
        return PlusOffer(
          package: package,
          discount: MonthlyDiscount.fromPrices(
            regular: renewal.price.amountMicros,
            regularText: renewal.price.formatted,
            reduced: phase.price.amountMicros,
            reducedText: phase.price.formatted,
            months: phase.recurrenceMode == RecurrenceMode.nonRecurring ? 1 : phase.billingCycleCount,
            metadata: offering.metadata,
          ),
        );
      }
    } else if (appleEligible && intro != null && intro.periodUnit == PeriodUnit.month && intro.periodNumberOfUnits == 1) {
      return PlusOffer(
        package: package,
        discount: MonthlyDiscount.fromPrices(
          regular: product.price,
          regularText: product.priceString,
          reduced: intro.price,
          reducedText: intro.priceString,
          months: intro.cycles,
          metadata: offering.metadata,
        ),
      );
    }

    return PlusOffer(
      package: package,
      discount: null,
    );
  }
}

/// Store-localized prices for a limited number of discounted monthly payments
class MonthlyDiscount {
  final String regularPrice;
  final String discountedPrice;
  final int months;
  final int percent;
  final Map<String, Object> metadata;

  /// Preserve the original currency formatting from the store
  const MonthlyDiscount({
    required this.regularPrice,
    required this.discountedPrice,
    required this.months,
    required this.percent,
    required this.metadata,
  });

  /// Ignore incomplete terms, free trials and prices without a saving
  static MonthlyDiscount? fromPrices({
    required num regular,
    required String regularText,
    required num reduced,
    required String reducedText,
    required int? months,
    required Map<String, Object> metadata,
  }) {
    if (months == null || months < 1 || reduced <= 0 || reduced >= regular || regularText.isEmpty || reducedText.isEmpty) {
      return null;
    }

    return MonthlyDiscount(
      regularPrice: regularText,
      discountedPrice: reducedText,
      months: months,
      percent: (100 * (regular - reduced) / regular).round().clamp(0, 99),
      metadata: metadata,
    );
  }

  /// Read the optional campaign emoji from the offering metadata
  String get campaignEmoji {
    final emoji = metadata['promotionEmoji'];
    return emoji is String ? emoji.trim() : '';
  }

  /// Accept a shared campaign title or translations in the offering metadata
  String campaignLabel(String languageCode) {
    final title = metadata['promotionTitle'];

    final text = title is String ? title : parseLocalizedText(title)?.forLanguage(languageCode);

    return [
      if (text != null && text.trim().isNotEmpty) text.trim(),
      if (percent > 0) '−$percent%',
    ].join(' ');
  }
}
