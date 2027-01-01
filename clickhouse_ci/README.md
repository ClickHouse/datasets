# ClickHouse CI — every test result of ClickHouse's continuous integration since 2021

Every commit of every pull request to [ClickHouse](https://github.com/ClickHouse/ClickHouse), and every commit of
master, is built and tested in hundreds of jobs: functional and integration tests under each sanitizer, on
x86 and ARM, stress tests, fuzzers, performance comparisons. This is the result of every test in
every one of those runs: 40.7 billion rows, and 30 to 300 million more every day.

- Source: the database that the CI writes to, table `default.checks`, which is also readable as `default.checks` on
  [play.clickhouse.com](https://play.clickhouse.com/play?user=play)
- Coverage: November 2021 to now
- Updates: hourly. A job's rows appear when it ends, so the last few hours are always incomplete
- License: published by ClickHouse, Inc., without terms of its own. ClickHouse is under the
  [Apache License 2.0](https://github.com/ClickHouse/ClickHouse/blob/master/LICENSE)

## Tables

| Table | Rows | Description |
|---|---|---|
| `clickhouse_ci_checks` | 40.7 B | One per test in every run of every job |

## Reading it

- **Failures**: `(test_status LIKE 'F%' OR test_status LIKE 'E%') AND check_status != 'success'`. `test_status` is the
  result of the test and its spelling varies (`FAIL`, `ERROR`, `failure`, `OK`, `success`, ...); `check_status` is the
  result of the job. A failed test in a job that succeeded did not count.
- **Master** is `pull_request_number = 0 AND head_ref = 'master'`. Release branches have `pull_request_number = 0` too.
- **The row with an empty `test_name` is the job itself**: use `test_name = ''` to count jobs or to sum
  `check_duration_ms`, which every row of the job repeats. A few percent of the jobs have no such row.
- **Always give a range of `check_start_time`.** The table is ordered by day, then check, then test. An index
  skips the blocks without failures, so a search for failures reads a small part of the rows.
- **`check_start_time` is the start of the test, not of the job, in the newer rows.** 7.3 million rows without
  a time have 1970-01-01.
- **`attributes`** holds measurements in the job rows since August 2026: processor, memory and disk of the machine
  (`attributes.host_cpu_avg_pct`), and for a whole workflow the machine time by type of runner.
- `workflow_name` is empty before August 2026.
- About 0.7% of the rows are exact duplicates, as in the source.

`commit_sha` joins `clickhouse_commits` of [clickhouse_git](../clickhouse_git/), and `pull_request_number` joins
`clickhouse_github_issues` of [clickhouse_github](../clickhouse_github/).

## Queries

| # | Query |
|---|---|
| 01 | [Commits of master with failures](queries/01_master_commits_with_failures.sql) |
| 02 | [Failed tests per million](queries/02_failures_per_million.sql) |
| 03 | [Every failure on master in a day](queries/03_failures_on_master.sql) |
| 04 | [Tests that fail in many pull requests](queries/04_tests_failing_in_many_pull_requests.sql) |
| 05 | [Tests run for pull requests](queries/05_tests_in_pull_requests.sql) |
| 06 | [Flaky tests](queries/06_flaky_tests.sql) |
| 07 | [Tests that have been failing for months](queries/07_failing_for_months.sql) |
| 08 | [Failure rate by day](queries/08_failure_rate_by_day.sql) |
| 09 | [The tests that take the most machine time](queries/09_slowest_tests.sql) |
| 10 | [The history of one test](queries/10_history_of_a_test.sql) |
| 11 | [Which builds find the most failures](queries/11_sanitizers.sql) |
| 12 | [Duration and failure rate of every job](queries/12_jobs.sql) |
| 13 | [How well the jobs use their machines](queries/13_machines.sql) |
| 14 | [Jobs by month since 2021](queries/14_jobs_by_month.sql) |
| 15 | [Error codes in the output of failed tests](queries/15_error_messages.sql) |
| 16 | [Pull requests from forks](queries/16_contributors_forks.sql) |

## How it is loaded

The source has no column that tells when a row was inserted, and rows arrive hours after the time they carry. So the
loader ([`lib.sh`](lib.sh)) counts the rows of every job on both sides, and copies the jobs that are short here. The
backfill, the hourly update and the repair of an interrupted run are this one operation over different ranges of time.
Once a day the row counts of all days are compared.

The columns are those of the source, with the repeated strings as `LowCardinality`. The order is different, and makes the
table about a fifth of the size. Rows of two private repositories (361 thousand) are left out: only the repositories listed in
`lib.sh` are copied.
