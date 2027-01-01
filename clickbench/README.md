# ClickBench results — every run of the analytical database benchmark, with its history

52,914 results of [ClickBench](https://benchmark.clickhouse.com/), the benchmark that runs the same 43
queries over the same 100 million rows in every analytical database: 264 systems on 101 kinds of
machines and cloud services. Each row is one run, with the time of every query, the load time and the size
of the data. This is the table that the history view of the website draws from.

- Source: the result files of [github.com/ClickHouse/ClickBench](https://github.com/ClickHouse/ClickBench),
  `<system>/results/<date>/<name>.json`
- Coverage: 2022-03-19 to now, about 150 to 250 new results a day, and 25 older results from 2013 to 2020
- Updates: hourly
- License: [CC BY-NC-SA 4.0](https://github.com/ClickHouse/ClickBench/blob/main/LICENSE) —
  see [License and attribution](#license-and-attribution)

## Tables

| Table | Rows | Description |
|---|---|---|
| `clickbench_results` | 52.9 K | one per result file: system, machine, date, query times, load time, data size |

The data that the benchmark queries is a different dataset: `metrica_hits_compatible` in [metrica](../metrica/).

## Reading it

- **An entry is a pair `(directory, name)`**, such as `('clickhouse', 'c6a.4xlarge.json')`. Its history is the
  rows with different `file_date`. For the current state take the newest row:
  `ORDER BY file_date DESC LIMIT 1 BY directory, name`.
- **Use `directory` to identify a system.** `system` is the display name, and it changed over time for some.
- **`result[q]` is `[cold, hot, hot]`** in seconds. Arrays count from 1, and the website numbers queries from 0, so
  its Q0 is `result[1]`. A failed query is `NULL`. The website takes the better of the two hot runs.
- **70% of the rows are ClickHouse Cloud**, which is measured daily in many sizes. Group by system before
  comparing counts.
- **Filter `NOT has(tags, 'historical')`** for what the website lists. The 188 historical results are old ones,
  some of them on 10 million or 1 billion rows, as their `name` tells.
- **6 rows are failed runs**, with the reason in `error` and no times.
- **`startup_time` and the concurrent test are recent**: 5,123 and 13,395 rows have them.
- The website adds `startup_time` to the cold runs of most systems; `result` is without it.

## Queries

| # | Query |
|---|---|
| 01 | [The history of one entry](queries/01_history_of_one_entry.sql) |
| 02 | [The leaderboard, by the formula of the website](queries/02_leaderboard.sql) |
| 03 | [What is loaded, by year](queries/03_what_is_loaded.sql) |
| 04 | [The fastest system on each query](queries/04_fastest_on_each_query.sql) |
| 05 | [Data size and load time](queries/05_size_and_load_time.sql) |
| 06 | [How each entry changed since its first result](queries/06_who_became_faster.sql) |
| 07 | [The queries that fail most often](queries/07_queries_that_fail.sql) |

## How it is loaded

The same way as `clickbench.results` on play.clickhouse.com, which the website reads, and with the same columns.
`populate/run.sh` and `update/run.sh` clone the repository, turn every result file into a row with
[`parse.py`](parse.py), and replace the table through a staging table. The conversion is that of
[`upload-history.py`](https://github.com/ClickHouse/ClickBench/blob/main/upload-history.py). The whole table is
replaced because old results get corrected, renamed and removed. Nothing is written when no result changed.

The fields `storage` and `hide`, which a few files have, are left out, as in the original table.

## License and attribution

ClickBench is published by ClickHouse, Inc. under CC BY-NC-SA 4.0. Credit
[ClickBench](https://github.com/ClickHouse/ClickBench). Many results were contributed by the
developers of the systems.
