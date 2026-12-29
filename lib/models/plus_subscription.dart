import 'package:intl/intl.dart';
import 'package:purchases_flutter/purchases_flutter.dart' show Store;

/// Billing details for the current account's active Plus entitlement
class PlusSubscription {
  final bool willRenew;
  final DateTime? expirationDate;
  final Store store;
  final String? managementUrl;

  /// Keep access when the store supplies no usable expiration date
  PlusSubscription({
    required this.willRenew,
    required String? expirationDate,
    required this.store,
    required this.managementUrl,
  }) : expirationDate = expirationDate == null ? null : DateTime.tryParse(expirationDate)?.toLocal();

  /// Format the billing date in the user's time zone and selected language
  String? formattedBillingDate({
    required String locale,
  }) {
    final date = expirationDate;
    return date == null
        ? null
        : DateFormat(
            'dd. MMMM yyyy',
            locale,
          ).format(date).toLowerCase();
  }
}
