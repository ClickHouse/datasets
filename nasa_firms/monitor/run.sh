#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows firms 100000000
# 18 months, not 45 days. FIRMS publishes these as one file per country per *year*, and not
# until the year is over: on 2026-11-14 the newest was 2025 and the table ended, correctly, at
# 2025-12-31. A 45-day window asserted a cadence the source has never had, and would have gone
# red every year from the first of January. 18 months still catches a loader that has stopped,
# which would fall years behind rather than months.
assert_query "the archive reaches the last year FIRMS has published" "
    SELECT max(acq_date) >= today() - INTERVAL 18 MONTH FROM \`$DB\`.firms"
assert_query "at least 80 countries" "SELECT uniqExact(country) >= 80 FROM \`$DB\`.firms"
monitor_finish
