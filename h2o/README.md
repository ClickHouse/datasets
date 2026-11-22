# h2o db-benchmark — five billion-row tables that exist only to be grouped

The benchmark that settled a lot of arguments about dataframe libraries. It started at H2O.ai in
2019, was abandoned in 2021, and has been maintained since 2023 by DuckDB Labs, who re-run it as
new versions of data.table, pandas, Polars, DuckDB, Spark, Arrow, DataFusion and ClickHouse
appear. The report is at
[duckdblabs.github.io/db-benchmark](https://duckdblabs.github.io/db-benchmark/).

The data has never been published. The benchmark ships a generator instead, and everyone who runs
it produces the files again on their own machine, which is why — unlike
[`tpch_sf100`](../tpch_sf100/) or [`ssb_sf100`](../ssb_sf100/) — you cannot simply download them from
anywhere. This is that generator's output, run once, with the seed the script has always used.

- Source: [duckdblabs/db-benchmark](https://github.com/duckdblabs/db-benchmark) —
  `_data/groupby-datagen.R`, about forty lines of **data.table**, with `set.seed(108)` in it
- Coverage: the **five datasets `_control/data.csv` marks active**, all of them a billion rows
- Updates: none. A fixed seed and a fixed generator make this a constant
- Licence: the generator is **MPL-2.0**; its output is numbers from a pseudorandom number
  generator and is not anybody's copyright

## Tables

| Table | Groups in `id1` | What is different about it |
|---|---|---|
| `h2o_g1_1e9_1e2_0_0` | 100 | the base case — this is the one the published numbers are from |
| `h2o_g1_1e9_1e1_0_0` | 10 | fewer, larger groups |
| `h2o_g1_1e9_2e0_0_0` | 2 | half a billion rows in each group |
| `h2o_g1_1e9_1e2_0_1` | 100 | the base case, **written in key order** |
| `h2o_g1_1e9_1e2_5_0` | 95 + NULL | the base case, **5% NULLs in every column** |
| `h2o_datasets` | — | the ledger: which generator revision produced what |

Each has the same nine columns. `id1` and `id2` are strings with K distinct values, `id3` is a
string with N/K of them; `id4`, `id5` and `id6` are the integer twins of those three; `v1` is an
integer in 1–5, `v2` in 1–15, and `v3` a double in [0, 100] — closed at both ends, because
`round(runif(N, max = 100), 6)` over a billion draws reaches both.

## The ten questions

They are in [`queries/`](queries/), numbered as the benchmark numbers them, and the first five
are the "basic" group and the last five the "advanced" one. Question 1 is the whole benchmark in
miniature:

```sql
SELECT id1, sum(v1) AS v1 FROM h2o_g1_1e9_1e2_0_0 GROUP BY id1
```

Question 10 groups by all six id columns at once and is the heaviest; question 6 wants an exact
median, which is the first thing on the list that cannot be done with a running total; question 8
wants the largest two values in each of ten million groups.

## Why the tables have no sort key

The table definitions have no `ORDER BY` clause at all, so ClickHouse writes the rows in the order
the generator produced them, which is random.

This is deliberate and it is the only honest choice. Nine of the ten questions group by a
different column — `id1`, `id2`, `id3`, `id1, id2`, `id4`, `id5`, `id6`, all six at once — so a
sort key on any one of them would make that question unrepresentatively fast and do nothing for
the rest. The same goes for `LowCardinality`: `id1` has a hundred distinct values and is the
textbook case for it, but ClickHouse groups a `LowCardinality` column by a different and much
faster code path, and the numbers everyone compares against were measured on plain `String`.

A benchmark table that has been helpfully indexed is not the benchmark. If you want to know what
ClickHouse can do with this data when it is allowed to try, change the schema — that is a
perfectly good experiment, it is just not this one.

## What the five variants are for

**K is the number of groups** and it is the first axis. A billion rows into a hundred groups, ten
groups, or two. The rows read are identical; only the width of the hash table changes, so the
difference in time is the cost of grouping and nothing else. Engines that parallelise aggregation
by partitioning on the key have nothing to partition at K = 2, and it shows.

**Sorted order is the second.** `_0_1` holds the same billion rows written in key order. An engine
that notices can aggregate in one pass with no hash table at all; ClickHouse will, with
`optimize_aggregation_in_order`, but only if it knows the data is in order, and here nothing
tells it. Comparing `_0_1` against `_0_0` is the point of having both.

**NULLs are the third.** `_5_0` blanks five percent of the *distinct values* of each id column —
so what goes missing from `id1` is five whole groups, not a scattering of rows — and five percent
of the *rows* of each v column. It is the only table here whose columns are `Nullable`, because
that is what it is measuring.

## The one thing to know about loading it

fwrite writes an NA as an empty unquoted field. ClickHouse's null representation in CSV is `\N`,
so the obvious load of `_5_0` puts an **empty string** in every blank id column and fails to parse
every blank numeric one. `format_csv_null_representation = ''` is what makes it right, and the
monitor checks for the empty strings rather than trusting it.

## Generating it yourself

```
Rscript _data/groupby-datagen.R 1e9 1e2 0 0
```

About thirteen minutes and 53 GB of CSV on this machine, and it peaked at 59 GB of memory,
because the generator builds the whole table in R before it writes anything.

The K = 2 case needs more, for a reason that is not obvious: `id3` is sampled from N/K distinct
strings, so at K = 100 the pool is ten million strings and at K = 2 it is five hundred million.
Measured, that is 87 GB rather than 59. The loader runs R under a `ulimit -v` for this reason —
a failed allocation inside R is an error message, where letting the kernel's OOM killer decide
means it picks the database.

The CSVs are not mirrored to this collection's `raw/` prefix. They are a quarter of a terabyte,
they are deterministic from a seed that has not changed since 2019, and the command above
reproduces them byte for byte.

## What the five cost on disk

| Table | Compressed |
|---|---|
| `h2o_g1_1e9_1e2_5_0` | 20.21 GiB |
| `h2o_g1_1e9_1e2_0_0` | 19.78 GiB |
| `h2o_g1_1e9_1e1_0_0` | 18.78 GiB |
| `h2o_g1_1e9_2e0_0_0` | 17.53 GiB |
| `h2o_g1_1e9_1e2_0_1` | 16.65 GiB |

Ninety-three gigabytes for five identically shaped tables, from 50 GB of CSV each. Two things
in that list are worth a second look. The **sorted** copy is the smallest, by three gigabytes
over the identical unsorted data — sorting by `id1`…`id6` puts equal values next to each other
and LZ4 gets them nearly free, which is a fair illustration of why real tables have sort keys
and why this one does not. And the **NULL** variant is the largest despite holding five percent
less information, because a `Nullable` column carries a separate byte-per-row null map.

## What is not here

**The join task.** The benchmark has one — `J1_1e9_NA_0_0` and its four right-hand tables — and
`_control/data.csv` does not mark it active, so the published report has no join numbers to
compare against. There would be no point measuring against nothing.

**The 1e7 and 1e8 sizes.** The benchmark retired them when machines got big enough that they
measured startup rather than work.

## See also

- [`one_billion_row_challenge`](../one_billion_row_challenge/) — the other generated billion-row
  aggregation, with one group-by column and a far simpler question
- [`ssb_sf100`](../ssb_sf100/), [`tpch_sf100`](../tpch_sf100/), [`tpcds_sf100`](../tpcds_sf100/) — generated
  benchmarks that measure joins and the optimiser rather than raw grouping
- [`clickbench`](https://benchmark.clickhouse.com/) — the analytics benchmark whose dataset,
  [`metrica`](../metrica/), is real web traffic rather than a generator
- [`jsonbench`](../jsonbench/), [`textbench`](../textbench/) — the collection's other benchmark
  corpora
