#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# Every check reads the small tables. clickpy_pypi is 3.8 trillion rows ordered by project, so
# anything that filters it by date reads a granule of nearly every project; its count() is free.
assert_min_rows clickpy_pypi 3700000000000
assert_query "the history starts on 2016-01-22" \
    "SELECT min(min_date) = '2016-01-22' FROM \`$DB\`.clickpy_pypi_downloads_max_min"
assert_fresh clickpy_pypi_downloads_per_day date '4 DAY'

# The duplicate and the hole detector. Every unit inserts into the daily table and into the raw
# table separately, each insert checked by range: a unit inserted twice, or into one and not the
# other, makes the first of these unequal. The totals are rebuilt from the daily table after every
# update, so the second says whether that rebuild has caught up.
assert_query "clickpy_pypi has exactly as many rows as clickpy_pypi_downloads_per_day sums to" \
    "SELECT (SELECT count() FROM \`$DB\`.clickpy_pypi) = (SELECT sum(count) FROM \`$DB\`.clickpy_pypi_downloads_per_day)"
assert_query "clickpy_pypi has exactly as many rows as clickpy_pypi_downloads sums to" \
    "SELECT (SELECT count() FROM \`$DB\`.clickpy_pypi) = (SELECT sum(count) FROM \`$DB\`.clickpy_pypi_downloads)"
assert_query "no day is missing in the last 90 days held" "
    SELECT uniqExact(date) = dateDiff('day', min(date), max(date)) + 1
    FROM \`$DB\`.clickpy_pypi_downloads_per_day
    WHERE date >= (SELECT max(date) FROM \`$DB\`.clickpy_pypi_downloads_per_day) - 89"
assert_query "over a billion downloads on each of the newest seven days" "
    SELECT min(c) > 1000000000 FROM (
        SELECT date, sum(count) AS c FROM \`$DB\`.clickpy_pypi_downloads_per_day
        WHERE date > (SELECT max(date) FROM \`$DB\`.clickpy_pypi_downloads_per_day) - 7 GROUP BY date)"

# Written by update/run.sh, which recounts its newest seven days at the source every night.
changed="$(state_get changed_days)"
if [ -n "$changed" ]; then
    monitor_fail "days changed at the source after they were copied (reload them by hand): $(tr '\n' ';' <<<"$changed")"
else
    monitor_ok "the newest seven days match the source"
fi

assert_min_rows clickpy_projects 19000000
assert_min_rows clickpy_project_to_repo_name 300000
assert_query "clickpy_countries has the ISO list" "SELECT count() >= 240 FROM \`$DB\`.clickpy_countries"
assert_query "clickpy_project_to_repo_name has one row per project" \
    "SELECT count() = uniqExact(project) FROM \`$DB\`.clickpy_project_to_repo_name"
monitor_finish
