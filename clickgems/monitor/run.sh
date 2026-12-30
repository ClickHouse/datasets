#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every check reads the small tables, as clickpy's do: clickgems_downloads is ordered by gem, so a
# filter by date reads a granule of nearly every gem; its count() is free.
assert_min_rows clickgems_downloads 250000000000
assert_query "the history starts on 2017-06-05" \
    "SELECT min(min_date) = '2017-06-05' FROM \`$DB\`.clickgems_downloads_max_min"
assert_fresh clickgems_downloads_per_day date '4 DAY'

# Every unit inserts the raw rows and each aggregate separately, each checked by range; a unit
# inserted twice, or into one table and not another, breaks one of these.
assert_query "clickgems_downloads has exactly as many rows as clickgems_downloads_per_day sums to" \
    "SELECT (SELECT count() FROM \`$DB\`.clickgems_downloads) = (SELECT sum(count) FROM \`$DB\`.clickgems_downloads_per_day)"
assert_query "clickgems_downloads has exactly as many rows as clickgems_downloads_total sums to" \
    "SELECT (SELECT count() FROM \`$DB\`.clickgems_downloads) = (SELECT sum(count) FROM \`$DB\`.clickgems_downloads_total)"

# Two days are missing at the source and cannot be filled from it: 2025-12-07 has no rows at all and
# 2026-12-04 has 16,384 (see README.md). Any other hole in the newest year is ours.
assert_query "no day is missing in the last 365 days held, other than 2025-12-07" "
    WITH (SELECT max(date) FROM \`$DB\`.clickgems_downloads_per_day) AS mx
    SELECT count() = 0 FROM (SELECT mx - number AS d FROM numbers(365))
    WHERE d != '2025-12-07'
      AND d NOT IN (SELECT DISTINCT date FROM \`$DB\`.clickgems_downloads_per_day WHERE date > mx - 365)"
# A weekend day is a third of a weekday: 56 to 90 million in the autumn of 2026, and 36 million on
# the Saturday after Christmas 2025. The two broken days at the source have 0 and 16,384 rows.
assert_query "over 30 million downloads on each of the newest seven days" "
    SELECT min(c) > 30000000 FROM (
        SELECT date, sum(count) AS c FROM \`$DB\`.clickgems_downloads_per_day
        WHERE date > (SELECT max(date) FROM \`$DB\`.clickgems_downloads_per_day) - 7 GROUP BY date)"

# What a day's replays removed is a fraction of the day, never most of it: a factor detected on a
# day that was not replayed would remove about half of an hour's rows, and show here. The exception is
# 2025-04-15, whose hours really were loaded 15, 10 and 7 times (see README.md).
assert_query "no day had more replay rows removed than it kept, other than 2025-04-15" "
    SELECT count() = 0 FROM (
        SELECT toDate(hour) AS d, sum(rows_removed) AS r FROM \`$DB\`.clickgems_downloads_replays GROUP BY d) AS x
    INNER JOIN (SELECT date AS d, sum(count) AS c FROM \`$DB\`.clickgems_downloads_per_day GROUP BY d) AS y USING d
    WHERE r > c AND d != '2025-04-15'"

assert_query "clickgems_countries has the ISO list" "SELECT count() >= 240 FROM \`$DB\`.clickgems_countries"
assert_min_rows clickgems_daily_downloads 600000000
# Once each, from RubyGems.org's dump; ClickGems' own copies hold every row twice.
assert_min_rows clickgems_rubygems 230000
assert_min_rows clickgems_versions 2000000
assert_min_rows clickgems_gem_downloads 2250000
assert_unique clickgems_rubygems id
assert_unique clickgems_versions id
assert_query "the RubyGems.org grand total is there" \
    "SELECT count() = 1 FROM \`$DB\`.clickgems_gem_downloads WHERE rubygem_id = 0 AND version_id = 0"
monitor_finish
