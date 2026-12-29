# Bite+ monthly discounts

Release the app with discount support once. Future campaigns use the existing RevenueCat monthly package and the same Plus entitlement.

## Set the price and dates

- **[App Store Connect](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions)** — Open the monthly subscription and create an introductory offer under Subscription Prices. Choose countries, dates, **Pay as you go**, the number of monthly payments and the reduced monthly price. Apple limits redemption to one introductory offer per subscription group. The paywall shows savings only when RevenueCat confirms eligibility.
- **[Google Play Console](https://support.google.com/googleplay/android-developer/answer/140504?hl=en)** — Add an offer to the existing auto-renewing monthly base plan. Choose **New customer acquisition** and a single discounted monthly pricing phase for one or more payments. Activate it when the campaign starts and deactivate it when it ends. Use Play-managed eligibility. Developer-determined offers require your own eligibility logic and can otherwise be shown to everyone.

The campaign dates control when people can sign up. The number of discounted payments controls how long each customer keeps the lower price. A customer who signs up on the last day still receives the full introductory period.

Keep one eligible offer active per plan during the campaign. [RevenueCat selects the default Google Play option](https://www.revenuecat.com/docs/subscription-guidance/subscription-offers) and can prioritize a trial over a discount. The paywall uses that same option at checkout. Free trials, mixed phases, multi-month upfront charges and Apple promotional offers for returning subscribers have no custom discount display.

## Optional campaign label

In RevenueCat, edit the metadata of the current offering. Merge these keys with any existing metadata.

```json
{
  "promotionTitle": {
    "en": "Christmas special",
    "hr": "Božićna ponuda"
  },
  "promotionEmoji": "🎄"
}
```

A plain string also works for a shared title. Both fields are optional. Remove them after the campaign so the next eligible discount does not inherit the label. Metadata alone cannot change billing or enable the discount. The app calculates the rounded percentage from store prices and shows the localized renewal amount.

## Verify the campaign

Use an eligible Apple sandbox account or Google Play license tester on a store-connected build. Debug builds use RevenueCat Test Store. The app also requires sandbox users to be registered as subscription testers for Plus access.

Reopen the paywall after store changes propagate and RevenueCat refreshes its cache. Compare the first payment, number of payments and monthly renewal price with the native purchase sheet before confirming. Check an ineligible account for the regular price and no campaign label. Repeat after the campaign ends. An already open paywall keeps its loaded terms until reopened.
