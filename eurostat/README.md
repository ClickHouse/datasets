# Eurostat — the whole European statistical system

Eight thousand datasets covering national accounts, prices, employment, trade, energy,
agriculture, health, transport, education, migration, crime, research and the environment, for
the EU, its member states, the candidate countries, EFTA and a long tail of partners. The
European counterpart of [`bls`](../bls/), [`frb`](../frb/) and [`bea`](../bea/) put together.

- Source: [ec.europa.eu/eurostat/api/dissemination](https://ec.europa.eu/eurostat/api/dissemination/)
  — one gzipped TSV per dataset, about 11 GB in total, no key and no registration
- Coverage: **every dataset in the dissemination database**, 7,610 of them, 7.6 billion
  observations
- Updates: daily. The inventory gives the last data change of every dataset for the cost of one
  request, so a run downloads the few dozen Eurostat touched overnight
- License: reuse **"for commercial or non-commercial purposes is authorised provided the source
  is acknowledged"**, under the Commission Decision of 12 December 2011 (2011/833/EU) — from
  Eurostat's [copyright notice](https://ec.europa.eu/eurostat/web/main/help/copyright-notice)

## Tables

| Table | Rows | What it is |
|---|---|---|
| `eurostat_observations` | 7.61 B | **every number**: dataset, series, period, date, value, flags |
| `eurostat_series` | 1.11 B | one row a series, with its composite key taken apart into a map |
| `eurostat_codes` | 293 k | what every dimension value means, in English |
| `eurostat_datasets` | 7,610 | the datasets, with titles, dimensions and what each contributed |

7,612,612,830 observations of 1,110,511,463 series, in **18.5 GiB** compressed. The biggest
single dataset is `AVIA_TF_ACA` — air transport by aircraft model and airport pair, 492 million
observations of 6.3 million series — and the deepest cross-products are the migration and census
tables, where 43 million series is one dataset.

## Finding anything

The hard part of Eurostat is knowing that the thing you want exists. Search the titles:

```sql
SELECT code, title, observations FROM eurostat_datasets FINAL
WHERE title ILIKE '%greenhouse gas%' ORDER BY observations DESC
```

Then look at `dimensions` to see what the dataset can be filtered on, and at `eurostat_codes` to
see what the values of each dimension mean. `queries/03_the_dimension_map.sql` does both in one
query and is the thing to run against an unfamiliar dataset.

## `series` is a composite key

Eurostat identifies a row by the values of that dataset's dimensions, joined with commas:
`A,CP_MEUR,B1GQ,DE` is annual, current million euro, gross domestic product, Germany. The order
is the dataset's own, and it is in `eurostat_datasets.dimensions`.

`eurostat_series.dims` is the same thing already split, which is how to filter on one dimension
without knowing the order:

```sql
SELECT o.date, o.value
FROM eurostat_observations AS o
INNER JOIN eurostat_series AS s ON s.dataset = o.dataset AND s.series = o.series
WHERE o.dataset = 'NAMA_10_GDP'
  AND s.dims['geo'] = 'DE' AND s.dims['na_item'] = 'B1GQ' AND s.dims['unit'] = 'CP_MEUR'
ORDER BY o.date
```

A code list means the same thing in every dataset — `unit` is one vocabulary for all 7,610 — so
`eurostat_codes` joins on dimension and code alone, unlike the per-survey code tables in
[`bls`](../bls/).

## Three things that will change your answer

**A dataset can mix frequencies.** `AVIA_PAOC` publishes annual, quarterly and monthly columns
in one table, so `1993`, `1993-Q1` and `1993-01` are three different observations that all begin
on 1 January 1993. Grouping by `date` without filtering `period_type` counts the year, its
quarters and its months and adds them together — about three times the right answer, and nothing
about the result looks wrong. `queries/05_mixed_frequencies.sql` lists every dataset it can
happen to.

**Rows that say nothing are not here.** The source is a dense matrix with `:` wherever a figure
does not exist, and most cells of most datasets are `:`. A row is stored only if it has a value
or a flag — so `:` with a `c` survives, because "confidential" is a statement about the world,
and `:` on its own does not become a row. Expect gaps in a time series and do not read them as
zero.

**`b` in `flags` is a break in the series.** It says the numbers on either side of that point are
not measuring the same thing — a change of definition, of classification, of coverage — and a
growth rate computed across it is meaningless.

`flags` is a code, and it resolves in `eurostat_codes` under dimension `obs_flag`, which has 93
entries because the codes compose: `bdep` is "break in time series, definition differs (see
metadata), estimated, provisional". The single letters are `p` provisional, `e` estimated, `d`
definition differs, `u` low reliability, `i` imputed by Eurostat, `f` forecast, `m` cannot exist,
`n` not significant.

A flag beginning `@` comes from the confidentiality list instead — `@C` confidential, `@N` not
for publication, 220 million rows between them, all with no value.

## Dates are period starts

`2020-Q1` is dated `2020-01-01`, `2020-01` is `2020-01-01`, `2020` is `2020-01-01`. Same as
[`bls`](../bls/) and [`bea`](../bea/), opposite to [`frb`](../frb/). `period` keeps Eurostat's
own label, because that is what its documentation and its API speak.

## How it is loaded

`files/inventory?type=data` lists every dataset with its download URL and the time its data last
changed — one request, four megabytes. That timestamp is the cache key: a dataset whose
`last_data_change` matches the local copy is not downloaded. A first run fetches all 7,610 at
four concurrent requests, which is deliberately slow for a public service of the European
Commission that generates each file on demand; a daily run fetches a few dozen.

The unpivot happens in ClickHouse rather than in a script. Each extract reads its own header out
of the file and `ARRAY JOIN` turns one line into one row per period, which is the difference
between a column-store scan and a Python loop over tens of billions of cells.

That header is read by the query and not substituted into it, and the reason is worth recording:
`ERT_BIL_EUR_D` is daily exchange rates since 1974 and has **13,950 period columns**. An array
literal of 13,950 strings is 180 KB of query text, and `sed` produced nothing at all for it —
which arrived as `Unknown expression identifier FORMAT`, because an empty query leaves
`FORMAT Native` to be parsed as a SELECT.

## See also

- [`bls`](../bls/), [`frb`](../frb/), [`bea`](../bea/) — the American equivalents, and the three
  agencies FRED aggregates
- [`world_bank_wdi`](../world_bank_wdi/) — the same questions for every country, annual
- [`baci`](../baci/) — bilateral trade flows, where Eurostat's Comext stops at the EU border
- [`epc`](../epc/), [`uk_price_paid`](../uk_price_paid/) — British administrative data at a much
  finer grain
