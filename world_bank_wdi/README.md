# World Development Indicators — the World Bank's cross-country panel

About 1,500 indicators for 265 economies from 1960 to the present: GDP, population, trade, health,
education, energy, governance. Nine million observations, and the starting point of most
cross-country development and growth econometrics.

- Source: [datatopics.worldbank.org/world-development-indicators](https://datatopics.worldbank.org/world-development-indicators/) —
  one 283 MB zip, six CSVs, no credentials and no rate limit
- Coverage: **1960 to 2025**, annual, 34% populated — see *Absence is not zero*
- Updates: checked weekly; the Bank releases quarterly (April, July, September, December)
- License: CC BY 4.0, **except** six SIPRI series which are not loaded — see *The license is per
  indicator*

## Tables

| Table | Rows | Description |
|---|---|---|
| `world_bank_wdi` | 8,996,329 | one (indicator, country, year) observation |
| `world_bank_wdi_notes` | 838,348 | the caveats attached to individual numbers |
| `world_bank_wdi_series` | 1,498 | what each indicator measures, its unit, source and limitations |
| `world_bank_wdi_countries` | 265 | the economies, and **which 48 of them are aggregates** |

## Forty-eight of the 265 "countries" are not countries

`WLD` is the world. `EUU` is the European Union. `LIC` is every low-income country at once. They
sit in the same table as Belgium and Chad, in the same files, with the same shape, and nothing in
an observation row distinguishes them. Summing across `country_code` counts most of the planet
several times — once as itself, once for its region, once for its income group, once for the
world:

```sql
SELECT sum(w.value)                       AS naive_total,       -- 86,636,488,075
       sumIf(w.value, NOT c.is_aggregate) AS countries_only,    --  7,965,363,923
       anyIf(w.value, w.country_code = 'WLD') AS world          --  7,988,550,201
FROM datasets.world_bank_wdi AS w
INNER JOIN datasets.world_bank_wdi_countries AS c USING (country_code)
WHERE w.indicator_code = 'SP.POP.TOTL' AND w.year = 2022;
```

An elevenfold overcount, from a query that looks right. `is_aggregate` is the fix, and every
cross-country aggregate in [`queries/`](queries/) joins it. The flag is derived rather than
published — the World Bank leaves `Region` empty for exactly these 48 and fills it for all 217
real economies — so the monitor checks it from both ends, and also checks that world population
is within 2% of the sum of the countries.

## Absence is not zero, and it is the common case

The source is a 398,468 × 66 grid of which 34% is populated. The rest is "not collected, not
reported, or not applicable" — not a value, and not stored. A country missing from a year did not
report zero, and a `LEFT JOIN` against a year range followed by `fillna(0)` turns "Chad did not
run a household survey" into "Chad had none". Coverage is also far from uniform across countries,
which is its own source of silent bias:

```sql
-- Which countries can actually support a thirty-year panel?  queries/04 ranks the worst.
SELECT countIf(indicator_code = 'SE.XPD.TOTL.GD.ZS') AS education_spending_years
FROM datasets.world_bank_wdi WHERE country_code = 'LIE' AND year >= 1996;   -- 6 of 30
```

## The license is per indicator

WDI is CC BY 4.0, and 1,489 of the 1,498 indicators say so in `world_bank_wdi_series.license_type`.
Three are CC BY 3.0 IGO. Six carry *SIPRI terms and conditions* — military expenditure and arms
transfers — and SIPRI's terms do not grant redistribution. Those six are **described** here but
have no observations and no notes:

```sql
SELECT indicator_code, indicator_name FROM datasets.world_bank_wdi_series
WHERE NOT startsWith(upper(license_type), 'CC BY');
```

The loader does not hardcode the six codes. It excludes every indicator whose license does not
begin "CC BY", so a series the Bank restricts in a future release is excluded the first time it is
loaded rather than the first time somebody notices. The monitor asserts no restricted observation
or note is present, and that the restricted rows are still described — the absence should be
visible and explained, not look like a gap.

For the military data itself, go to [SIPRI](https://www.sipri.org/databases/milex).

## Long, not wide

`WDICSV.csv` is 398,468 rows of (country, indicator) against 66 year columns. That shape means a
schema change every January, a query naming a year naming a column, and 17 million empty cells.
Unpivoted it is nine million rows of (indicator, country, year, value) — the same data in the
shape every question about it has. The year columns are read from the header rather than
hardcoded, so next year's release loads without an edit.

The sort key is `(indicator_code, country_code, year)`. A question here is almost always about one
indicator, and one indicator is 1/1500th of the table.

## Two silent ways the source fights back

**Every CSV has a UTF-8 BOM.** ClickHouse's `CSVWithNames` matches columns by name, and a name
that does not match is not an error — it is an empty column. The BOM glues itself to the first
header field, so `Country Code` becomes `﻿Country Code` and the key column of every table loads
as empty strings with nothing to show for it. The loader strips it, then checks each header
against what it was written for and fails the load if it moved.

**The year field in the note files is dirty, two ways.** It is written `YR2004`, except that
28,925 of the 850,111 footnote rows pad it to `YR2005␣␣␣␣` and 92 write it lowercase as `yr2005`.
`substring(Year, 3)` on the padded form gives `2005␣␣␣␣`, which parses to 0 — a note belonging to
no year — and a `LIKE 'YR%'` filter drops the lowercase ones without a word. Both were caught by
the monitor asserting that an observation note has all three of its keys, which is why that
assertion exists. The loader now pulls the four digits out with a regex.

## Loading

```
world_bank_wdi/populate/run.sh      # ~5 minutes, idempotent
```

Every table is replaced whole, through a staging table, and the swap only happens if the new
version is not short — a release that unpacks but parses to nothing must not replace a good table
with an empty one. There is no ledger of units because there is only ever one unit: the release.

A release **restates history** rather than appending to it. A country's 1994 GDP changes in 2026
when its statistical office rebases, and a new indicator arrives with sixty years of back data.
So the weekly update is a conditional `GET` on the zip's `Last-Modified`, and a reload when it
moves — which is the populate script.

## See also

- [`acs_pums`](../acs_pums/) and [`lodes`](../lodes/) — US microdata, where WDI is aggregates
- [`opsd`](../opsd/), [`eia930`](../eia930/), [`energy_charts`](../energy_charts/) — the energy
  series WDI carries annually, at hourly resolution
