#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows ghcnh 5000000000
assert_query "observations at most 3 days old" "SELECT max(timestamp) >= now() - INTERVAL 3 DAY FROM \`$DB\`.ghcnh"
# Bounded rather than absolute until the backfill finishes. GHCNh writes 999 and -999 as
# missing-data codes and the loader only started nulling them on 2026-11-15, so the years
# already in the table still carry 6,623 of them in temperature out of 5,786,625,892 rows -
# one in a million, and far more in visibility. The years loaded from here on are clean and a
# single mutation will clear the rest; see the task. The quantile band is what a unit change
# or a column read from the wrong field would move.
assert_query "temperatures are plausible" "
    SELECT quantile(0.0001)(temperature) > -80 AND quantile(0.9999)(temperature) < 55
       AND countIf(temperature < -95 OR temperature > 60) / count() < 0.0001
    FROM \`$DB\`.ghcnh WHERE timestamp >= now() - INTERVAL 30 DAY AND temperature IS NOT NULL"
monitor_finish
