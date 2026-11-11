# BEA — the national accounts of the United States

Gross domestic product and everything it is made of, from the Bureau of Economic Analysis: the
NIPA tables as 3,550,901 observations of 10,750 series, annual from 1929, quarterly from 1947,
monthly from 1959. This is where the GDP number comes from.

- Source: [apps.bea.gov/national/Release/TXT](https://apps.bea.gov/national/Release/TXT/) — five
  flat files, 85 MB, no key and no registration
- Coverage: **1929 to the latest estimate**, every NIPA series BEA publishes for machines
- Updates: daily, reloading everything — the whole download is a minute
- Licence: **public domain**, as a work of the United States government

BEA's documented route is its API, which needs a free key. These files need nothing, hold the
same numbers, and are what BEA's own interactive tables are built from.

## The third agency in the FRED replacement

[`bls`](../bls/) has prices and employment, [`frb`](../frb/) has rates and money, and this has
output and income. Between them they are what FRED aggregates from the three agencies it draws
most heavily on — and unlike FRED, whose [terms](https://fred.stlouisfed.org/legal/) forbid
incorporating its content "in any database, compilation, archive, cache, or other medium", all
three are public domain at the source.

## Tables

| Table | Rows | What it is |
|---|---|---|
| `bea_observations` | 3.55 M | **every number**: series, frequency, period, date, value |
| `bea_series` | 10,750 | what each series measures, in what metric, and what it rolls up into |
| `bea_table_lines` | 15,541 | which series is on which line of which published table |
| `bea_tables` | 321 | the table numbers everyone cites — "Table 1.1.5" and the rest |

## `freq` is part of the key

The same series is published annually, quarterly and monthly, and those are **rows of one table**
rather than three tables. A query that filters on `series` alone interleaves the annual figure
for 2024 with the four quarters of 2024, each stated at an annual rate — which for a level series
looks like noise and for a percent-change series looks like a different economy.

```sql
SELECT date, value FROM bea_observations
WHERE series = 'A191RX' AND freq = 'Q' ORDER BY date
```

## The thousands separators

BEA writes `"105,322"`, not `105322`. A CSV reader takes the quotes off and leaves the comma, so
a float conversion returns NULL for every value above a thousand — that is, for most of the
national accounts — and leaves a table that is correct wherever the economy was small and empty
where it was not. The loader strips them before converting, and the monitor checks both that
nothing failed to parse and that the large values are still large.

Otherwise this is an unusually clean source: **there are no missing values at all**. Every one of
the 3,550,901 rows is a number.

## Dates are period starts

A quarterly observation of 1947Q1 is dated `1947-01-01`, monthly `1967M01` is `1967-01-01`. Same
as [`bls`](../bls/), **opposite to [`frb`](../frb/)**, which dates a period at its end. Three
federal agencies, two conventions; `toStartOfMonth` on both sides is how you join across them.
`period` keeps BEA's own string — `1929`, `1947Q1`, `1967M01` — because that is what BEA's
documentation and API speak.

## The same quantity, published eight ways

Personal consumption expenditures is current dollars, chained dollars, a Fisher price index, a
Fisher quantity index, a share of the total, and percent changes of most of those — each its own
series with its own code. `metric` and `calculation` are the two halves of "what kind of number
is this":

```sql
SELECT series, label, metric, calculation FROM bea_series
WHERE label = 'Personal consumption expenditures' ORDER BY series
```

Adding a level to a percent change is the easy mistake and nothing in the value stops you.

The last letter of a series code is usually the metric — `A191RC` nominal GDP, `A191RX` real GDP
in chained 2017 dollars, `A191RL` its percent change — but treat that as a mnemonic rather than
a rule.

## Reproducing a published table

`bea_table_lines` is what makes "give me Table 1.1.5 as BEA prints it" a join rather than a piece
of application code that has to know the series codes:

```sql
SELECT l.line_no, s.label, round(o.value / 1000, 1) AS billions
FROM bea_table_lines AS l
INNER JOIN bea_series AS s ON s.series = l.series
INNER JOIN bea_observations AS o ON o.series = l.series AND o.freq = 'A' AND o.period = '2024'
WHERE l.table_id = 'T10105' ORDER BY l.line_no
```

A series can appear on several tables, so this is a many-to-many; `line_no` orders a table and
means nothing across tables.

## The hierarchy has loose ends

`bea_series.parents` is an array because 332 of the 10,750 series roll up into more than one
aggregate — the NIPA hierarchy is a directed graph, not a tree. And **31 parent references
dangle**: `A2099C`, `W380RC` and about twenty others are named as somebody's parent and never
described anywhere in BEA's register, so walking upwards can run off the end. Check before you
recurse.

## What is not here

**The regional accounts.** State and county personal income and GDP are published as about 220 MB
of zips at [apps.bea.gov/regional/zip](https://apps.bea.gov/regional/zip/), equally key-free.
They have a different shape — one column per year, to be unpivoted — and are not loaded yet.

**Fixed assets, input-output, international transactions and the industry accounts**, which BEA
publishes through other routes.

## See also

- [`bls`](../bls/) — prices, employment and wages; the same period-start convention
- [`frb`](../frb/) — rates, money and the financial accounts; period *ends*
- [`world_bank_wdi`](../world_bank_wdi/) — national accounts for every country, annual
- [`sec_financials`](../sec_financials/) — the same economy counted firm by firm
