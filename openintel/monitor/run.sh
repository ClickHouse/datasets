#!/usr/bin/env bash
# runner: inline
# The backfill runs for weeks, so every check here has to hold while it is a tenth done: they compare
# the tables against the loader's own record of what it put in them, and sample rather than scan the
# trillion-row table.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows openintel_loads 10

# A unit is recorded only once its rows are in, so the two must agree exactly - but only while
# nothing is loading. A month in flight has its rows in the table and no record yet, and a month
# being redone has had its partition dropped and still has one, so during a load they legitimately
# differ in both directions. The write lock is how we know: if it can be taken, the loader is idle.
loading=0
exec 8>"$STATE_DIR/write.lock"
flock -n 8 || loading=1
for pair in \
    "fdns:openintel_fdns" \
    "rir_rdns:openintel_rir_rdns" \
    "rir_whois:openintel_rir_whois" \
    "cctld:openintel_cctld_domains" \
    "prefix_top_lists:openintel_prefix_top_lists" \
    "as_top_lists:openintel_as_top_lists"; do
    ds="${pair%%:*}"; table="${pair#*:}"
    if [ "$loading" = 1 ]; then monitor_ok "$table against the loader's record (skipped, a load is running)"; continue; fi
    assert_query "$table holds exactly what the loader recorded" "
        SELECT (SELECT count() FROM \`$DB\`.\`$table\`)
             = (SELECT sum(rows) FROM \`$DB\`.openintel_loads FINAL WHERE dataset = '$ds')"
done

# Sampled, not scanned: this table is heading for a trillion rows.
# Names come off the wire fully qualified, trailing dot and all. A handful are not - the root zone
# measurement holds exactly one 'domena' - so this bounds them rather than forbidding them.
assert_query "measured names are fully qualified" "
    SELECT count() = 0 OR (countIf(query_name = '') = 0 AND countIf(NOT endsWith(query_name, '.')) / count() < 0.001)
    FROM (SELECT query_name FROM \`$DB\`.openintel_fdns LIMIT 1000000)"

# The date comes from the object's path and the timestamp from the measurement itself; a run that
# straddles midnight puts them a day apart, anything more means they are out of step.
assert_query "the run date and the record timestamps agree" "
    SELECT count() = 0 OR countIf(abs(dateDiff('day', date, toDate(timestamp))) > 1) / count() < 0.01
    FROM (SELECT date, timestamp FROM \`$DB\`.openintel_fdns LIMIT 1000000)"

assert_query "every row names the measurement it came from" "
    SELECT count() = 0 OR countIf(source = '' OR basis NOT IN ('toplist', 'zonefile')) = 0
    FROM (SELECT source, basis FROM \`$DB\`.openintel_fdns LIMIT 1000000)"

# A registry object without a range is not an object.
assert_query "registry objects carry an address range" "
    SELECT count() = 0 OR countIf(start_address = '' OR end_address = '') = 0
    FROM (SELECT start_address, end_address FROM \`$DB\`.openintel_rir_whois LIMIT 1000000)"

assert_query "top list weights are fractions" "
    SELECT count() = 0 OR countIf(weight <= 0 OR weight > 1) = 0
    FROM \`$DB\`.openintel_as_top_lists"

# Both rankings of a week are loaded together, so a week with only one of them is a half-done load.
assert_query "each week has both rankings" "
    SELECT count() = 0 OR countIf(n != 2) = 0 FROM (
        SELECT week_start, uniqExact(ranking) AS n FROM \`$DB\`.openintel_prefix_top_lists GROUP BY week_start)"

monitor_finish
