# Constant-folding an `and()` drops the aggregation, and the query returns one row per row

## Summary

When every argument of an `and()` in the SELECT list folds to a constant, and at least one of
those arguments contained an aggregate function, the aggregate is removed from the query and
the query stops being an aggregating query. A scalar aggregate — no `GROUP BY` — must return
exactly one row. These return one row per row of the input.

```sql
SELECT max(a) >= 0 AND max(b) >= 0 FROM t   -- 10 rows for a 10-row table; should be 1
```

`or()` with the same shape is correct, and an `and()` with one argument that survives folding
is correct, so the aggregation is only lost on the path where the whole `and()` collapses.

Both analyzers are affected. Reproduced on 26.11.1.705, and on `enable_analyzer = 0`.

This is a correctness bug rather than a cosmetic one: it produces a wrong row count on a
non-empty table, a wrong row count on an empty one, and a hard error when the query is used
as a scalar subquery. It is also a resource hazard — see "How this was found" below, where the
query materialised 1.7 trillion rows into a client.

## Reproduction

```sql
CREATE TABLE t (a UInt32, b UInt32) ENGINE = MergeTree ORDER BY tuple();
INSERT INTO t SELECT number, number FROM numbers(10);

SELECT 'A one aggregate, folds       ', count() FROM (SELECT max(a) >= 0                 FROM t);
SELECT 'B two aggregates, both fold  ', count() FROM (SELECT max(a) >= 0 AND max(b) >= 0 FROM t);
SELECT 'C two aggregates, one folds  ', count() FROM (SELECT max(a) >= 0 AND max(b) <  5 FROM t);
SELECT 'D same as B but with OR      ', count() FROM (SELECT max(a) >= 0 OR  max(b) >= 0 FROM t);
SELECT 'E aggregate AND literal      ', count() FROM (SELECT max(a) >= 0 AND 1           FROM t);
```

```
A one aggregate, folds            1      correct
B two aggregates, both fold      10      WRONG, expected 1
C two aggregates, one folds       1      correct
D same as B but with OR           1      correct
E aggregate AND literal          10      WRONG, expected 1
```

`a` and `b` are `UInt32`, so `max(a) >= 0` is a tautology and folds to `1`. In B both
arguments fold and the result is `1 AND 1`; in E it is `1 AND 1` as well. In C the second
argument is not constant, `max(b)` survives, and the query aggregates correctly.

The literal does not have to be true — `max(a) >= 0 AND 0` is also wrong, for the same reason:
both arguments are constant. But `max(a) < 100 AND 0` is correct, because `max(a) < 100` is not
constant. The trigger is "every argument folded", not "the result is false".

## Three ways it shows up

**1. One row per row instead of one row.** As above.

**2. Zero rows on an empty table.** A scalar aggregate must return one row whatever the input.

```sql
CREATE TABLE e (a UInt32, b UInt32) ENGINE = MergeTree ORDER BY tuple();

SELECT count() FROM (SELECT max(a) >= 0 AND max(b) >= 0 FROM e);   -- 0, expected 1
SELECT count() FROM (SELECT max(a) >= 0 AND max(b) <  5 FROM e);   -- 1, correct
```

**3. A hard error when used as a scalar subquery.**

```sql
SELECT (SELECT max(a) >= 0 AND max(b) >= 0 FROM t) AS scalar;
```

```
Code: 125. DB::Exception: Scalar subquery returned more than one row.
(INCORRECT_RESULT_OF_SCALAR_SUBQUERY)
```

## The plan has no aggregation step

```sql
EXPLAIN SELECT max(a) >= 0 AND max(b) >= 0 FROM t;
```

```
Output: 1

ReadFromMergeTree (default.t)
   Read type: Default
   Parts: 1 | Granules: 1
   Output: Empty
```

Against the correct form:

```sql
EXPLAIN SELECT max(a) >= 0 AND max(b) < 5 FROM t;
```

```
Output: max(b) < 5

Aggregating
│  Keys:
│  Aggregates: max(b)
│  Skip merging: 0
└──ReadFromPreparedSource (_statistics_min_max_projection)
```

The `Aggregating` step is gone entirely, and the read is left producing one row per row with
the constant projected on top. Note also that `EXPLAIN SYNTAX` does **not** show this — it
prints the query with the aggregates still present, so the fold happens after that stage:

```sql
EXPLAIN SYNTAX SELECT max(a) >= 0 AND max(b) >= 0 FROM t;
```

```
SELECT and(greaterOrEquals(max(a), 0), greaterOrEquals(max(b), 0))
FROM t
```

That is worth knowing because it is the first thing anyone reaches for, and it is reassuring
and wrong. Counting the rows the query actually returns is the way to see it.

## Scope

| | |
|---|---|
| version | 26.11.1.705 (official build), aarch64 |
| analyzer | affected with the default analyzer **and** with `enable_analyzer = 0` |
| engines | reproduced on `MergeTree`; not engine-specific as far as tested |
| `or()` | not affected |
| workaround | add `GROUP BY` (`... FROM t GROUP BY 1 = 1` returns 1 row), or wrap an argument so it does not fold, e.g. `toUInt8(max(a) >= 0) AND toUInt8(max(b) >= 0)` returns 1 row |

Settings tried that do **not** change the behaviour:
`optimize_arithmetic_operations_in_aggregate_functions=0`, `convert_query_to_cnf=0`,
`optimize_substitute_columns=0`.

## Suggested fix

Whatever rewrites a fully-constant `and()` should preserve the query's aggregating nature when
any folded-away argument contained an aggregate function. Either keep the aggregate in the
plan and project the constant over its single row, or mark the query as aggregating so that an
`Aggregating` step with no keys is still inserted. The `or()` path already produces the right
answer for the identical shape, which may be the easier of the two to copy.

## How this was found, and why it is worth more than a wrong row count

In a monitoring script in the ClickHouse public-datasets collection:

```sql
SELECT max(origin_asn) <= 4294967295 AND max(peer_asn) <= 4294967295 FROM bgp_ribs
```

Both columns are `UInt32`, so both comparisons are tautologies, so the whole `and()` folded —
exactly case B. `bgp_ribs` has 1.7 trillion rows, and the check was being run by a shell
script that captured the result into a variable.

The consequences on 2026-11-05 and 2026-11-06 were a `clickhouse client` and a `bash` process
reaching 180 GB and 173 GB resident and being killed by the kernel; the writer running out of
memory and taking an unrelated 350-billion-row backfill's insert down with it; and the
collection's nightly monitoring sweep recording nothing for three nights, because it walks
datasets in order and never got past this one.

The query was intended to be a cheap assertion over a couple of aggregates. There is no
`LIMIT` anywhere that would have saved it, and nothing in the query text suggests it returns
more than one row.
