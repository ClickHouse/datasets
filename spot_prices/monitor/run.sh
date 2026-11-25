#!/usr/bin/env bash
# runner: inline
# The check that matters here is completeness, not freshness.
#
# Most of this table is an archive that will never change, and the one way it has actually gone
# wrong is a month that loaded part of itself and said it had finished: SpotLake altered its CSV
# header seven times across 2023, and a column named in a structure but missing from a
# CSVWithNames header is silently defaulted rather than rejected, so two thirds of March 2023
# turned into zero timestamps and were dropped by a WHERE. Row counts looked healthy throughout.
# The snapshot halves are one file per snapshot, so counting DISTINCT TIMESTAMPS and comparing
# against the file count the import recorded detects that directly, which counting rows cannot.
#
# It has to be the file count and not the cadence. The obvious check - 4,464 ten-minute slots in
# a 31-day month - fails on data that is perfectly loaded, because the archive itself has holes:
# September 2023 stops on the 18th and October 2023 is missing 629 of its snapshots. Those are
# the source's outages, not ours, and a monitor that cries about them is a monitor nobody reads.
#
# Freshness is only asserted when the live feed can actually run. Without AWS credentials the
# five-minute collector is a no-op, and a check that fails forever is one nobody reads.
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows spot_prices 1000000000
assert_min_rows spot_prices_sources 50

assert_query "every SpotLake month still accounts for every file it was imported from" "
    WITH months AS (
        SELECT cloud, toStartOfMonth(date) AS month, uniqExact(time) AS stamps
        FROM \`$DB\`.spot_prices WHERE source = 'spotlake'
        GROUP BY cloud, month)
    SELECT count() = 0 FROM \`$DB\`.spot_prices_sources AS l FINAL
    INNER JOIN months AS m
        ON m.cloud = l.cloud AND m.month = toDate(concat(substring(l.unit, -7), '-01'))
    WHERE l.source = 'spotlake' AND l.files > 0 AND m.stamps != l.files"

# The source dropped its Region column for eight days in June 2023 and those rows are kept
# unlabelled rather than discarded. That is only defensible while it stays exactly that window -
# an empty region appearing anywhere else means a loader has started losing the column again.
assert_query "an empty region occurs only in the known June 2023 Azure window" "
    SELECT count() = 0 FROM \`$DB\`.spot_prices
    WHERE region = '' AND NOT (cloud = 'azure' AND date BETWEEN '2023-06-16' AND '2023-06-24')"

assert_query "both kinds of observation are present" \
    "SELECT uniqExact(observation) = 2 FROM \`$DB\`.spot_prices"

assert_query "all three clouds are present" \
    "SELECT uniqExact(cloud) = 3 FROM \`$DB\`.spot_prices"

assert_query "the AWS event history still reaches back to 2014" \
    "SELECT min(date) <= '2014-05-01' FROM \`$DB\`.spot_prices WHERE source = 'aws-api'"

# The 2024-06 .. 2026-01 stretch exists only because the Cloud mirror filled it, and the mirror's
# own longest silence there is twelve minutes. An hour without a single AWS event anywhere in it
# means a window was lost - or a monthly unit landed short and the ledger was written anyway.
assert_query "the AWS event feed has no hour-long silence between 2024-03-10 and 2026-01-07" "
    SELECT max(nt - t) < 3600 FROM (
        SELECT t, leadInFrame(t) OVER (ORDER BY t ROWS BETWEEN CURRENT ROW AND 1 FOLLOWING) AS nt
        FROM (SELECT DISTINCT time AS t FROM \`$DB\`.spot_prices
              WHERE cloud = 'aws' AND source = 'aws-api'
                AND time >= '2024-03-10 06:36:16' AND time <= '2026-01-07 05:34:20'
              -- The span's own ends as sentinels: without them a lost first or last window
              -- leaves no pair of timestamps to measure, and the check passes over it.
              UNION ALL SELECT toDateTime('2024-03-10 06:36:16')
              UNION ALL SELECT toDateTime('2026-01-07 05:34:20')))
    WHERE nt > t"

assert_query "every ledger unit has rows in the table" "
    SELECT count() = 0 FROM (
        SELECT unit, first_time, last_time FROM \`$DB\`.spot_prices_sources FINAL
        WHERE rows = 0 OR last_time <= first_time)"

if command -v aws >/dev/null 2>&1 && aws sts get-caller-identity >/dev/null 2>&1; then
    assert_fresh spot_prices time '2 HOUR'
    assert_query "at least 25 AWS regions in the last day" \
        "SELECT uniqExact(region) >= 25 FROM \`$DB\`.spot_prices WHERE source = 'aws-api' AND time >= now() - INTERVAL 1 DAY"
elif [ -n "${MARKETING_CH_HOST:-}" ]; then
    # Without our own credentials the Cloud mirror IS the live feed (decided 2026-11-25), so the
    # freshness question moves to it. A day of slack covers the hourly pull plus a slow night;
    # anything older means the collector behind the mirror has stopped, as it did on 2026-01-07.
    assert_fresh spot_prices time '1 DAY'
else
    log "no usable AWS credentials and no Cloud mirror: nothing is live, so only the archive is checked"
fi

monitor_finish
