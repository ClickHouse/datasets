# FAOSTAT — what the world grows, eats, trades, fertilises and emits

The Food and Agriculture Organization's whole statistical database: 69 domains, **171,530,714
observations**, about 245 countries and territories, 1961 to last year. Crop and livestock
production, food balances, a trade matrix between every pair of countries, prices, land and
water use, fertiliser and pesticide use, greenhouse gas emissions from agrifood systems,
employment, investment, food security, and the cost of a healthy diet.

- Source: [bulks-faostat.fao.org](https://bulks-faostat.fao.org/production/datasets_E.json) —
  one zip per domain, 1.5 GB in total, no key and no registration
- Coverage: **every domain in FAO's bulk catalogue**, all 69
- Updates: weekly. FAO revises each domain on its own calendar and a release restates history, so
  the load replaces everything
- License: **CC BY 4.0**. Cite FAO as the source; nothing may imply FAO endorses the user

## Tables

| Table | Rows | What it is |
|---|---|---|
| `faostat_observations` | 171.5 M | **every number**: domain, area, item, element, year, unit, value, flag |
| `faostat_datasets` | 69 | the domains, with FAO's description and its own declared row count |

There is no codes table, because there is nothing to join: FAO's "normalized" files carry the
code *and* the label for every dimension in every row, so `area`, `item` and `element` are
readable as they stand. They are `LowCardinality`, so the repetition costs almost nothing.

## The catalogue hands you a reconciliation

FAO's bulk catalogue declares `FileRows` for every domain. Almost no source tells you how many
rows its file should have; this one does, so `faostat_datasets` keeps both numbers and the
monitor asserts they agree. All 69 match exactly.

```sql
SELECT code, name, rows_declared, rows_loaded FROM faostat_datasets FINAL
ORDER BY rows_declared DESC
```

## Three things that will change your answer

**An element is not a unit.** One item carries many elements — wheat has `Area harvested` in
hectares, `Yield` in hundred grams per hectare and `Production` in tonnes — all in the same
`value` column. Filtering on `item` alone and summing adds hectares to tonnes. Always filter
`element`, and read `unit`.

**An area can be an aggregate, and one of them is disguised.** `World`, `Africa`,
`European Union (27)` and `Net Food Importing Developing Countries` sit in the same column as
Belgium; FAO's aggregate codes are 5000 and above, so excluding them is the first fix.

It is not enough. **Area code 351, "China", is an aggregate** of 41 "China, mainland", 96 Hong
Kong, 128 Macao and 214 Taiwan — and its code is *below* 5000, among the countries. For wheat in
2022 that is 137.7 million tonnes counted twice, which is exactly the gap between "every country"
and FAO's own World figure:

| | million tonnes |
|---|---|
| every area | 3,639 |
| codes under 5000 | 946 |
| codes under 5000, without 351 | **808** |
| FAO's own `World` | **808** |

**45% of the table has no area at all.** The detailed trade matrix is 52 million rows reporting a
*pair* of countries and the development-flows domain another 13 million; both put their countries
in `dims`, under FAO's own column names, and leave `area` empty. That is what the file says, and
inventing a single reporting area would be a lie about it.

## `dims` is whatever else the domain carries

Only `Element`, `Unit`, `Value` and `Flag` appear in all 69 domains. Most have `Area`, `Item` and
`Year` as well; the trade matrices have `Reporter Countries` and `Partner Countries`; the
household survey domains have `Survey` and `Indicator` and no year. The common dimensions are
columns and everything else is a map keyed by the source's own column name:

```sql
SELECT dims['Reporter Countries'], dims['Partner Countries'], sum(value)
FROM faostat_observations WHERE dataset = 'TM' AND element = 'Export value' AND year = 2022
GROUP BY 1, 2 ORDER BY 3 DESC LIMIT 10
```

Where the information lives also moves between domains. In the production domains the *item* is
a crop and the *element* is what is measured about it; in the consumer price domain the *item*
is the index and the element is just `Value`. Look before assuming.

## Flags

`A` is a government's own official figure, `E` an FAO estimate, `I` imputed, `M` missing, `X` a
figure from another international organization. An `A` and an `E` in the same series mean the
line you are plotting changes from a measurement to a model part way along.

## See also

- [`world_bank_wdi`](../world_bank_wdi/) — development indicators, overlapping on agriculture
- [`baci`](../baci/) — bilateral trade flows reconciled between reporters, which FAO's matrix is
  not
- [`eurostat`](../eurostat/) — European agriculture at a much finer regional grain
- [`bls`](../bls/) — American food prices, in the CPI's average price data
