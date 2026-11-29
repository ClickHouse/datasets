#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

F="\`$DB\`.ooni_fastpath"
C="\`$DB\`.ooni_daily_counts"
L="\`$DB\`.ooni_loads"

assert_min_rows ooni_fastpath 3700000000
assert_min_rows ooni_raw_index 2700000000
assert_min_rows ooni_test_lists 30000
assert_min_rows ooni_daily_counts 4500

# Against OONI's own count, day by day, and measured from the table rather than from the ledger
# the loader plans with. A total, a date range or a share per country is satisfied by a fraction
# of the data; this is not. Days younger than three are still collecting late uploads.
#
# Except where OONI's own table holds a measurement more than once, which its count includes and
# this table, keeping one row per measurement, does not (2026-04-23: 1,872,154 counted, 1,673,057
# measurements). Such a day passes if the API returned rows for all of OONI's count and the table
# still holds what the load left there.
assert_query "every day settled for 3 days holds at least 99% of OONI's count for it" "
    SELECT countIf(n < 0.99 * c.measurement_count
                   AND NOT (a.returned >= 0.99 * c.measurement_count AND n >= a.held)) = 0
    FROM $C AS c
    LEFT JOIN (SELECT toDate(measurement_start_time) AS day, count() AS n FROM $F
               WHERE measurement_start_time >= '2012-01-01' GROUP BY day) AS t ON t.day = c.day
    LEFT JOIN (SELECT day, max(source_rows) AS returned, argMax(day_rows, loaded_at) AS held
               FROM $L FINAL WHERE kind = 'api_day' GROUP BY day) AS a ON a.day = c.day
    WHERE c.day < today() - 3 AND c.measurement_count > 0"
assert_query "the table holds at least 99.5% of OONI's measurements up to 3 days ago" "
    SELECT (SELECT count() FROM $F WHERE toDate(measurement_start_time) < today() - 3)
         >= 0.995 * (SELECT sum(measurement_count) FROM $C WHERE day < today() - 3)"

# The verdicts are what people come for. Over the last 30 settled days, which come from the API,
# the anomaly and confirmed counts must agree with OONI's own aggregation of the same table. Its
# categories are exclusive - an anomaly there is one that is neither confirmed nor a failure, a
# confirmed one is not a failure - which matched 2026-11-25 exactly (179,586 and 15,932 of 15,933).
assert_query "anomaly and confirmed counts of the last 30 settled days agree with OONI's within 1%" "
    WITH (SELECT (countIf(anomaly AND NOT confirmed AND NOT msm_failure), countIf(confirmed AND NOT msm_failure)) FROM $F
          WHERE toDate(measurement_start_time) BETWEEN today() - 33 AND today() - 4) AS ours,
         (SELECT (sum(anomaly_count), sum(confirmed_count)) FROM $C
          WHERE day BETWEEN today() - 33 AND today() - 4) AS theirs
    SELECT abs(ours.1 - theirs.1) <= 0.01 * theirs.1 AND abs(ours.2 - theirs.2) <= 0.01 * theirs.2"

# API days are inserted with an anti-join, so a measurement is never there twice - unless that
# went wrong, or the export overlaps an API day it should not.
assert_query "no measurement twice in the last 60 days" "
    SELECT count() = uniqExact(measurement_uid) FROM $F
    WHERE toDate(measurement_start_time) >= today() - 60"

assert_query "measurements at most 2 days old" "
    SELECT max(measurement_start_time) >= now() - INTERVAL 2 DAY FROM $F
    WHERE toDate(measurement_start_time) BETWEEN today() - 7 AND today()"

# Every non-empty export file is in the ledger. OONI's export is finished history, so this only
# changes if OONI starts exporting again - which would be worth knowing.
assert_query "every non-empty fastpath export file and all 28 index shards are loaded" "
    SELECT (SELECT count() FROM s3('https://ooni-data-eu-fra.s3.eu-central-1.amazonaws.com/clickhouse_export/csv/fastpath_*.csv.zstd', NOSIGN, One) WHERE _size >= 1024)
         = (SELECT count() FROM $L FINAL WHERE kind = 'fastpath_export')
       AND (SELECT count() FROM $L FINAL WHERE kind = 'raw_index') >= 28"
# Every column is in the index's sort key, so only identical lines collapse and the table should
# hold what the 28 inserts wrote. A count, not uniqExact: 2.7 billion strings exceed the monitor's
# memory, and measurement_uid is not unique here anyway.
assert_query "the raw index holds what its 28 files did" "
    SELECT (SELECT count() FROM \`$DB\`.ooni_raw_index)
         >= 0.999 * (SELECT sum(rows) FROM $L FINAL WHERE kind = 'raw_index')"
# For 2020-10 to 2021-11 OONI's index has no measurement_uid. Keyed on it alone, the first load
# collapsed all of those entries into six rows; this is the check that would have caught it. The
# empty uid leads the sort key, so it reads only those granules.
assert_query "the raw index keeps its entries without a measurement_uid (2020-10 to 2021-11)" "
    SELECT count() >= 100000000 FROM \`$DB\`.ooni_raw_index WHERE measurement_uid = ''"
assert_query "a day of 2023's measurements can be found in the raw index by measurement_uid" "
    SELECT countIf(measurement_uid IN (
               SELECT measurement_uid FROM \`$DB\`.ooni_raw_index WHERE measurement_uid IN (
                   SELECT measurement_uid FROM $F WHERE toDate(measurement_start_time) = '2023-03-15')))
           >= 0.99 * count()
    FROM $F WHERE toDate(measurement_start_time) = '2023-03-15'"

assert_query "the core tests are all present in the last week" "
    SELECT hasAll(groupUniqArray(test_name), ['web_connectivity', 'telegram', 'whatsapp', 'signal', 'tor', 'dnscheck'])
    FROM $F WHERE toDate(measurement_start_time) >= today() - 7"
monitor_finish
