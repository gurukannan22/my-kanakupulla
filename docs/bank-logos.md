# Bank logos

The catalog checks 54 bank symbols from
[praveenpuglia/indian-banks](https://github.com/praveenpuglia/indian-banks)
through jsDelivr at commit `3f23351`:

```text
https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/<code>/symbol.svg
```

The [source map](../lib/data/bank_logo_sources.dart) pairs bank slugs with
their lowercase IFSC prefixes. The picker lists every bank in the app's
bank catalog. Choose **Other bank** to enter a name manually. When a logo
is unavailable, the picker and Home display the bank's initials.

Home uses the account's bank, card issuer, or a matching account name for the
logo. Tamil Nadu Grama Bank uses the emblem from the
[bank's official header artwork](https://tngb.bank.in/public/img/logo/tngb_new_logo.svg).
The app crops the emblem from the header's embedded image and caches it as a
small PNG. Both “Tamil Nadu” and “Tamilnadu” resolve to the same logo.

HSBC and American Express use site artwork. AU Small Finance, City Union,
IndusInd, CSB, ESAF, Federal, Nainital and RBL use the bank publisher’s
180 px app icon. Five other banks have no source and display initials.

The December 2026 audit checked the 54 upstream bank SVGs, raster source
dimensions for 87 provider and bank domains, and the 15 co-brand icons.
Several Google favicon responses were only 16–48 px despite requesting
128 px. The source map now includes verified site artwork or publisher app
icons for all 26 Offline Gold Plan jewellers plus the other provider domains
(switching 180 px jeweller app icons to 256 px, replacing wide/low-res
Kirtilals, NAC, Prince, PC Jeweller (`pcjPicks.svg`) and TBZ
(`Tribhovandas_Bhimji_Zaveri.svg`) marks, adding missing Vummidi, Tanishq and
Bhima app icons, and replacing the timed-out AVR Swarna Mahal site icon).
Marketed app marks may include the product name. Licence review is pending.

Upgraded logos use a new disk key on first display (`hd2:` for jewellers,
`hd1:` for other upgraded providers and banks). Other entries retain their
existing keys. Requests for the same logo share one fetch and subsequent
displays use memory or disk. Raster badges decode at the device-pixel width
of the displayed tile; downloads retain the 150 KiB cap. The largest checked
jeweller override was ~101 KB.

## Credit card list and co-brand logos

[`assets/catalogue/credit_cards.json`](../assets/catalogue/credit_cards.json)
lists 51 cards with artwork from each issuer's own site or image CDN, checked on
2026-12-15. The add and edit account screens open it from the card name field;
choosing a card fills the name, provider bank, saved catalogue link and
co-brand. Matching cards display `CardArtwork` on Home's Credit cards grid, the
Accounts list, Account Detail, and the Add/Edit Account name preview. When
artwork fails to load or no card matches, the card's co-brand logo or bank logo
is shown instead. Axis Bank product pages return HTML for most image paths, so
only Magnus and Neo have Axis art.

`coBrandLogoUrls` in the source map caches square icons for all 15 co-brands in
`knownCoBrands` (including the user-supplied Amazon Pay PNG and Play Store icons
for the remaining co-brands) in `bank_logos.db` under `cobrand:<slug>` and
renders them via `CoBrandLogo` with monogram fallback.

The migration `20261215120000_credit_card_catalogue.sql` creates
`credit_card_issuers` and `credit_card_catalogue` in Supabase with read-only RLS
and seeds the same rows. Keep the asset and the migration in step;
`test/card_catalogue_test.dart` checks that every asset card is seeded.
The earlier `docs/credit-card-*.json` drafts were folded into these files.

## Payment network logos

`paymentNetworkLogoUrls` in the source map lists marks for Visa, Mastercard,
RuPay, Maestro, American Express, Diners Club, JCB, Discover, UnionPay and UPI.
`PaymentNetworkLogo` caches them under `network:<key>`
(`paymentNetworkKey` in `account_credit.dart`) and shows the short name until
a logo loads. The card marks come from
[datatrans/payment-logos](https://github.com/datatrans/payment-logos) through
jsDelivr at commit `b4175c7`. They are licensed CC BY-SA 4.0, so the app's
licences screen must credit them before release. `-alt` keys use the version on
the brand colour, shown in dark mode. The UPI marks come from Wikimedia Commons
(`UPI-Logo-vector.svg`, plus `UPI_logo.svg` as `upi-alt`). The network
trademarks belong to their owners, and both sources still need the licence
review. The logos appear on the Add/Edit card network chips, Home card tiles
and the UPI ID row in Account Detail.

## Device cache

`BankLogoCache` fetches a symbol the first time it is shown and stores logo
bytes in `bank_logos.db` for offline use. The cap is 150 KiB per SVG symbol. The official Tamil Nadu header has a 1.5 MiB download limit and only its emblem is cached.
A missing symbol is retried after seven days. A connection failure can be
retried on the next request. Upgrading the cache clears the legacy PNGs and
misses so the app can fetch the SVGs.

## Public release

The upstream repository has no licence file. Ask its author for permission
before releasing the app publicly. The logos are the banks' trademarks and
identify the associated banks.

Offline Gold Plan jewellers use the same domain overrides and logo cache.

## Subscription and recharge brands

`serviceLogoUrls` in the [source map](../lib/data/bank_logo_sources.dart) holds
App Store icons for 28 brands. The others use Google's site icon service with
the brand's domain. The addresses came from Apple's app lookup in December 2026;
the images themselves have not been checked in the app yet. Licence review is
pending.

When one brand logo is missing, the app asks for all of them, a few at a time,
so the requests don't show which services the owner uses. A website or logo
link that the owner types is fetched on its own: an image address from that
site, a plain website through Google's site icon service. Logos are kept on the
phone. Until one arrives, the brand shows its initials on its colour.
