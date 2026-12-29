import 'package:intl/intl.dart';

/// Billing details for the current account's active Plus entitlement
class PlusSubscription {
  final bool willRenew;
  final DateTime? expirationDate;
  final String? managementUrl;

  /// Keep access when the store supplies no usable expiration date
  PlusSubscription({
    required this.willRenew,
    required String? expirationDate,
    required this.managementUrl,
  }) : expirationDate = expirationDate == null ? null : DateTime.tryParse(expirationDate)?.toLocal();

  /// Format the billing date in the user's time zone and selected language
  String? billingText(String locale, String Function(String key, String date) translate) {
    final date = expirationDate;
    if (date == null) {
      return null;
    }

    return translate(
      willRenew ? 'paywallRenewsOn' : 'paywallAccessEndsOn',
      DateFormat.yMMMMd(locale).format(date),
    );
  }
}
