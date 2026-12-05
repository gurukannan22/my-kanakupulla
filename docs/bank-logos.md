# Bank logos

The catalog maps 54 bank symbols from
[praveenpuglia/indian-banks](https://github.com/praveenpuglia/indian-banks)
through jsDelivr at commit `3f23351`:

```text
https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351/assets/logos/<code>/symbol.svg
```

The [source map](../lib/data/bank_logo_sources.dart) pairs each bank's slug
with its lowercase IFSC prefix. `BankLogo` draws SVGs on a white tile and
shows a coloured monogram while loading or if a symbol cannot be displayed.
NSDL Payments Bank and the five co-operative and rural banks go straight to
the monogram. North East Small Finance Bank's symbol shows the slice brand.

Flutter rendered the pinned symbols for SBI, PNB, HDFC, Kotak and ICICI
correctly. Bandhan Bank and Jio Payments Bank rendered their gradients.
Nine symbols use monograms because the SVGs rendered blank, with incorrect
colours, or failed to decode:

- Blank or failed to decode: Federal Bank, Nainital Bank, and RBL Bank.
- Incorrect colours or missing detail: AU Small Finance Bank, City Union Bank,
  CSB Bank, ESAF Small Finance Bank, HSBC, and IndusInd Bank.

## Device cache

`BankLogoCache` fetches a symbol the first time it is shown and stores SVG
bytes in `bank_logos.db` for offline use. The cap is 150 KiB per symbol.
A missing symbol is retried after seven days. A connection failure can be
retried on the next request. Upgrading the cache clears the legacy PNGs and
misses so the app can fetch the SVGs.

## Public release

The upstream repository has no licence file. Ask its author for permission
before releasing the app publicly. The logos are the banks' trademarks and
identify the associated banks.
