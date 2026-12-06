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

Five banks have no source, and nine use initials because their upstream SVGs
rendered incorrectly in Flutter. These include IndusInd Bank and City Union
Bank. North East Small Finance Bank uses its slice brand symbol.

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
