# nadac — what US pharmacies pay for every drug, every week since 2013

17.5 million weekly drug prices: the National Average Drug Acquisition Cost, CMS's survey of
the invoice prices retail pharmacies pay wholesalers, published as a full price list every week
since November 2013. Every one of the 679 weekly lists is kept, not just the latest.

- Source: [data.medicaid.gov](https://data.medicaid.gov/), one dataset per calendar year
  ("NADAC (National Average Drug Acquisition Cost) 2013" to the current year)
- License: public domain, [US Government Works](https://www.usa.gov/publicdomain/label/1.0/)
- Updates: daily check; CMS re-issues the current year once a week

## Tables

| Table | Rows | Description |
|---|---|---|
| `nadac` | 17,498,032 | one per drug product (NDC) per weekly list, 2013-11-28 to 2026-11-25 |
| `nadac_files` | 14 per build | which yearly files each build read, with their row counts |

## What the number is

NADAC is **what the pharmacy paid**, per unit — per tablet (`EA`), millilitre (`ML`) or gram
(`GM`) — averaged over a monthly survey of chain and independent pharmacies. It is not what a
patient pays, and not what Medicaid reimburses: states pay NADAC *plus* a dispensing fee. It
excludes rebates and discounts that are not on the invoice, which for brand drugs is most of
the competition.

```sql
SELECT toYear(as_of_date) AS year, round(avg(nadac_per_unit), 2) AS usd_per_pen
FROM datasets.nadac WHERE ndc = '00074433902'   -- Humira 40 mg/0.8 ml pen
GROUP BY year ORDER BY year
```

| year | usd_per_pen |
|---|---|
| 2013 | 1,148.02 |
| 2016 | 1,910.37 |
| 2019 | 2,518.28 |
| 2022 | 3,107.07 |
| 2023 | 3,364.23 |
| 2026 | 3,366.60 |

Biosimilars reached the US market in 2023. Humira's invoice price stopped rising and did not
fall.

Generics went the other way. Following the same 6,000-odd generic products from 2014 to today,
the median one costs **56%** of what it did in 2014
([queries/05](queries/05_generic_price_index.sql)).

## Two dates per row

`as_of_date` is the week of the list; `effective_date` is when that price last changed. A price
that held for a year appears in 52 lists with one effective date, so "the price on day X" is
the row with the latest `as_of_date` at or before X. 5,720 rows (0.03%) announce a price before
it takes effect, up to a year ahead — 2015-01-01 prices already in the 2014-12-31 list.

NADAC prices a *drug*, not a package: every NDC of one drug and strength carries the same
price, so a drug-level question should group by `ndc_description`, not by `ndc`.

## Codes

`classification_for_rate_setting`: `G` generic, `B` brand, `B-ANDA` treated as a brand but
approved under an abbreviated (generic) application, `B-BIO` a biosimilar (from 2022). The
`explanation_codes`, in CMS's words, shortened:

| code | meaning |
|---|---|
| 1 | calculated from the most recently completed pharmacy survey |
| 2 | the new survey was within ±2% of the current NADAC, so the old one was carried forward |
| 3 | adjusted for a change in published pricing, or after an inquiry to the help desk |
| 4 | carried forward from the previous file |
| 5 | calculated based on package size |
| 6 | grouped across CMS's single-source/innovator/non-innovator categories, where state payment practice differs from the category |

## How the load works

The yearly files are frozen except the current one, which CMS re-issues every week under a new
URL. The table is small — 1.7 GB of CSV — so a change to any year rebuilds the whole table from
local copies through a staging table and swaps it in; only the changed year is downloaded. A
replace cannot double-count.

The files are read **by position**. Their headers changed spelling in 2021 and back in 2023
(`NADAC_Per_Unit`, `"nadac_per_unit"`, `NADAC Per Unit`), so reading by name would fill some years
with empty columns; the loader checks every header against the expected sequence instead. Dates
are month-first in three spellings (`12/05/2013`, `1/12/2022`, `11/21/2013 12:00:00 AM`) and are
parsed with an explicit format — `parseDateTimeBestEffort` reads some of them day-first.
