# BACI — reconciled bilateral trade, every country pair and every product

258.6 million trade flows: who sold what to whom, at six-digit product detail, every year since
1995. CEPII's reconciliation of UN Comtrade, and the standard input to gravity models, export
complexity measures and anything else that needs one number per flow rather than two.

- Source: [CEPII](https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37) — one 2.3 GB
  zip, no registration, no rate limit
- Coverage: **1995–2023**, annual, HS92 nomenclature
- Updates: checked monthly; CEPII releases about once a year, and a release is a reload — see
  *A release restates everything*
- License: [Etalab 2.0](https://www.etalab.gouv.fr/wp-content/uploads/2018/11/open-licence.pdf)
  (open, redistribution permitted with attribution). Cite Gaulier & Zignago (2010), *BACI:
  International Trade Database at the Product-Level*, CEPII Working Paper N°2010-23.

## Tables

| Table | Rows | Description |
|---|---|---|
| `baci` | 258,605,562 | one flow: year, exporter, importer, HS6 product, value, quantity |
| `baci_products` | 5,022 | the HS6 nomenclature and what each code means |
| `baci_countries` | 238 | numeric country code to name and ISO codes |
| `baci_years` | 29 | the load ledger, one row per year |

## Why not just use Comtrade

Comtrade is free and is the source. The problem is that every flow is in it twice and the two
copies disagree: France's record of what it sold Spain and Spain's record of what it bought from
France differ on value, on tonnage, and sometimes on whether the trade happened at all. Exports
are reported FOB and imports CIF, so the importer's number includes freight and insurance; the
two are filed in different months; and countries differ enormously in how much effort they put
into the returns.

CEPII estimates the CIF/FOB margin, weighs each reporter by how reliable it has proved, and
publishes **one number per flow**. That is the entire value proposition, and it is why published
trade econometrics runs on BACI rather than on the raw source.

```sql
-- Each flow appears exactly once; the raw source would have it twice and disagreeing.
SELECT count() = uniqExact((year, exporter, importer, product)) FROM datasets.baci;
```

## Values are thousands of dollars

A flow of `1.25` is $1,250, not $1.25. This is CEPII's unit and it is kept, because converting it
would make every figure anyone has published from BACI disagree with this table by a factor of a
thousand. Quantities are metric tons, so `value / quantity` is dollars per kilogram.

```sql
-- World merchandise trade, in dollars.
SELECT sum(value) * 1000 FROM datasets.baci WHERE year = 2022;   -- ~2.0e13
```

## Quantity is missing for about 2.5% of flows, and that is not zero

The value is always there — a customs declaration carries a price — but the tonnage often is not.
275,073 of 2020's 10.6 million flows have no quantity. The column is `Nullable`, so `avg` and
`sum` skip them instead of averaging in zeroes, and a unit value comes out null rather than
infinite. [`queries/05`](queries/05_unit_values.sql) shows the difference it makes.

## Two traps, both silent

**The product code has a leading zero.** 347 of the 5,022 HS6 codes begin with `0` — chapter 01
is live animals, 09 is coffee and spice. Read as a number, `010111` becomes `10111`, matches no
product in `baci_products`, and every live horse quietly leaves the analysis. The column is a
string, the loader declares it rather than letting inference guess, and the monitor checks that
flows still use six-character codes beginning with zero — checking the code table alone would
not help, since a referential check passes happily if *both* sides lost the zero.

**The same trade is published seven times.** CEPII ships BACI in HS92, HS96, HS02, HS07, HS12,
HS17 and HS22 — the Harmonized System is renumbered every few years and the whole history is
reclassified into each revision. These are not seven datasets but one dataset in seven
classifications, and summing across them would count world trade seven times. **HS92 is loaded**,
because it is the only revision spanning the entire 1995–2023 period in a consistent
nomenclature, which is what a long panel needs. Every table carries an `hs` column so another
revision could be appended later, and the monitor asserts there is still only one.

## A release restates everything

CEPII re-estimates the reconciliation from scratch each January, so V202501 and V202401 disagree
about 2010 — by small amounts, but everywhere. A table holding some years from each would be
wrong in a way no row count could detect, and appending a new release over an old one would
double every year.

So the loader refuses to add a year from a release different from the one already present, the
monitor asserts every year shares one `version`, and the monthly update script only *reports* a
new release. Moving to it is a deliberate truncate-and-reload that takes hours.

## Loading

```
baci/populate/run.sh              # 2.3 GB download, 8.4 GB unpacked, ~30 minutes
BACI_ONLY=2020 baci/populate/run.sh
```

A year is the unit of work — one CSV, ~9 million rows — recorded in `baci_years` with both the
line count of the file and what `query_log` says the insert wrote. They must be equal: a short
insert here would be a year of world trade missing a few million flows, and no later query would
look wrong. The load appends and a failed year undoes its own parts by name.

## See also

- [`world_bank_wdi`](../world_bank_wdi/) — the macro aggregates, joinable on `country_iso3`
- [`uk_price_paid`](../uk_price_paid/), [`companies`](../companies/) — other economic microdata
