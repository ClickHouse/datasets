# Federal Reserve Board — rates, money and the financial accounts of the United States

The federal funds rate every business day since July 1954, the Treasury yield curve, industrial
production monthly since 1919, the Fed's own balance sheet every Thursday, and the double-entry
balance sheet of the whole American economy quarterly since 1945. Eighteen statistical releases,
15 million observations, public domain.

- Source: [federalreserve.gov/datadownload](https://www.federalreserve.gov/datadownload/) — one
  zip per release, SDMX-ML inside, no key and no registration. 81 MB of zips, 1.2 GB of XML
- Coverage: **1919 to this week**, every series the Board publishes through the Data Download
  Program
- Updates: daily, reloading everything — the whole download is under a minute
- Licence: **public domain**, as a work of the United States government

## This and `bls` are the open replacement for FRED

FRED aggregates these statistics and cannot be republished: its
[terms](https://fred.stlouisfed.org/legal/) forbid incorporating its content "in any database,
compilation, archive, cache, or other medium". The statistics themselves are United States
government works in the public domain, published in bulk by the agencies that make them.
Everything FRED labels "Board of Governors of the Federal Reserve System" is here; everything it
labels "U.S. Bureau of Labor Statistics" is in [`bls`](../bls/).

## Tables

| Table | Rows | What it is |
|---|---|---|
| `frb_observations` | 15.1 M | **every number**: release, series, date, value, status |
| `frb_series` | 54 k | one row a series, with its name, frequency, unit and decoded dimensions |
| `frb_codes` | 2.4 k | what every dimension's code means, per release |
| `frb_releases` | 18 | the releases, with what each contributed and when it was prepared |

The whole thing is 56 MiB compressed from 546 MiB of columns.

## The sentinel, which is the only way to get this badly wrong

`value` is NULL when `status` is not `'A'`. The Board does not leave a missing figure empty — it
writes a sentinel into the value, and **the sentinel is `-9999` in most releases and `-999999` in
H.4.1**. Nothing in the number marks it: as a percentage per year, −9999 is not an outlier that
an eye catches in a mean of a thousand days, and 1.22 million of the 15.1 million rows are
sentinels.

So the rule here is about the status and not about the number:

| `status` | Means | Rows | With a value |
|---|---|---|---|
| `A` | Normal | 13,853,017 | all |
| `ND` | No data | 939,321 | none |
| `NA` | Not available | 280,679 | none |
| `NC` | Not calculable | 504 | none |

Forty-nine rows really do hold −9999 with a normal status — in the financial accounts that is
minus $9,999 million — and they are kept, which is why the test is on the status.

## Dates are period **ends**

A monthly observation of January 1919 is dated `1919-01-31`, a quarterly one of 2003Q3 is
`2003-09-30`, an annual one is 31 December. **This is the opposite of [`bls`](../bls/)**, which
dates a monthly observation on the first of the month. Joining the two on `date` returns an empty
result with no error and nothing to suggest why; `toStartOfMonth` on both sides is the fix, and
`queries/08_joining_bls.sql` does exactly that to put the policy rate beside the inflation rate.

## The names are mnemonics

`RIFLGFCY10_N.B` is the ten-year Treasury yield, `FL152090005.Q` household net worth,
`RXI$US_N.B.EU` the euro. None of it is guessable, so search `frb_series.long_name` first:

```sql
SELECT release, series, long_name, freq, attrs FROM frb_series
WHERE long_name ILIKE '%constant maturity%' AND long_name ILIKE '%10-year%'
```

The suffix after the last dot is the frequency — the same quantity is published as several
series, daily and monthly and annual, and `freq` is a code (`9` business-daily, `129` monthly,
`162` quarterly) that resolves in `frb_codes` under `CL_FREQ`. `attrs` is the rest of the
mnemonic decoded, with keys that differ by release: instrument and maturity for the interest
rates, sector and instrument for the financial accounts, bank size and loan type for the loan
officer survey. Each resolves in `frb_codes` — and the join needs `release`, because `CL_INST` in
H.15 is money-market instruments and in Z.1 is balance-sheet instruments.

`unit_mult` is a property of the series and is the other factor-of-a-million mistake: a Currency
series in Z.1 or H.4.1 is in millions of dollars.

## What is in it

| Release | Series | What |
|---|---|---|
| Z.1 | 41,716 | the financial accounts — every sector's assets and liabilities, 1945 on |
| H.4.1 | 1,332 | the Fed's balance sheet, weekly |
| G.17 | 2,681 | industrial production and capacity utilisation, 1919 on |
| H.8 | 1,411 | assets and liabilities of commercial banks |
| H.15 | 263 | selected interest rates — fed funds, the Treasury curve, 1919 on |
| H.10 | 87 | foreign exchange rates, daily since 1971 |
| CP, G.19, G.20, H.3, H.6 | | commercial paper, consumer credit, finance companies, aggregate reserves, money stock |
| SLOOS, SCOOS, E.2, CHGDEL, DSR, FOR, PRATES | | the bank lending surveys, charge-offs, debt service ratios, policy rates |

Z.1 is half the dataset on its own. Three releases have stopped: E.2 in 2017, H.3 in 2020, and
FOR's last observation is 2024.

## The Data Download Program is being retired

Every file this loader downloads carries the notice in its own header:

> The Data Download Program (DDP) application is being retired. During the week of November 9,
> the "Build Your Package" feature in the Data Download Program (DDP) will be removed in
> preparation for the eventual retirement of the DDP. For complete release data, please refer to
> data release pages. For customized data retrieval, please use the tools available through
> Federal Reserve Economic Data (FRED).

The feature being removed is the series picker. The whole-release endpoint this loader uses —
`Output.aspx?rel=<REL>&filetype=zip`, with no series parameter — still answers, and is what the
Board means by "complete release data". The monitor asserts that all eighteen releases load and
that H.15 is within ten days of today, so the day it stops working is the day it is noticed
rather than the day someone queries a stale table. The fallback is the per-release CSV on each
release's own page.

Note what the notice recommends in its place: FRED, whose terms forbid redistributing what it
holds. This takes the same statistics from the Board that produces them.

## See also

- [`bls`](../bls/) — the other half: prices, employment, wages. Joins through `toStartOfMonth`
- [`sec_financials`](../sec_financials/) — company fundamentals, the firm-level counterpart
- [`world_bank_wdi`](../world_bank_wdi/) — the same questions for every country, annual
- [`stocks`](../stocks/) — market prices, for the asset side
