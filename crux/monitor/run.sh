#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows crux_origins 30000
assert_min_rows crux_months 1

# The ledger holds BigQuery's own row count for each month, taken before the export. These
# agreeing is the correctness story for the whole dataset: it is what proves the export, the
# Parquet read and the per-era projection together lost nothing.
assert_query "every loaded month holds exactly the rows BigQuery reported" "
    SELECT countIf(rows_loaded != bq_rows) = 0 FROM \`$DB\`.crux_months FINAL"
assert_query "the table holds the ledger's total" "
    SELECT (SELECT count() FROM \`$DB\`.crux_origins) = (SELECT sum(rows_loaded) FROM \`$DB\`.crux_months FINAL)"
assert_query "a month is loaded once" "
    SELECT count() = uniqExact(month) FROM \`$DB\`.crux_months FINAL"
assert_query "months are first-of-month and inside CrUX's range" "
    SELECT min(month) >= toDate('2017-10-01') AND max(month) <= today()
       AND countIf(toDayOfMonth(month) != 1) = 0 FROM (
           SELECT DISTINCT month FROM \`$DB\`.crux_origins)"

# Histogram integrity. Densities are a distribution and sum to about 1; bins must line up with
# their starts and ends, which is the thing a wrong arrayMap index would break silently.
#
# All of these are checked on the newest month, not on all 2.21 billion rows. They are
# structural - a loader either builds the arrays in step or it does not - and an unbounded
# version of the first one ran for 61 minutes on 2026-11-06 and stalled lib/monitor-all.sh
# behind it, which is how the collection stops being monitored at all. `month` is the first
# sort key, so this prunes to the one month's parts.
NEWEST="month = (SELECT max(month) FROM \`$DB\`.crux_origins)"
assert_query "every histogram has matching start, end and density arrays" "
    SELECT countIf(length(largest_contentful_paint.start) != length(largest_contentful_paint.density)) = 0
    FROM \`$DB\`.crux_origins WHERE $NEWEST"
# On the aggregate row, and only there. A density in CrUX is a share of the *origin's* traffic,
# not of the row's: https://123av.com in 202509 sums to 0.3021 on desktop, 0.6573 on phone and
# 0.0400 on tablet, 0.9994 together. The row that sums to 1 by itself is the one covering every
# form factor, where BigQuery leaves form_factor null and the projection writes ''. Checking all
# the rows instead called half the table broken - 52% of 25.7 million - and was wrong about every
# one of them.
assert_query "densities look like a distribution" "
    SELECT countIf(abs(arraySum(first_contentful_paint.density) - 1) > 0.02) / count() < 0.02
    FROM \`$DB\`.crux_origins
    WHERE $NEWEST AND form_factor = '' AND length(first_contentful_paint.density) > 0"
# And the other half of the same fact: the form factors of one origin add up to the whole of it.
# Sampled on the newest month, because this is a GROUP BY over every origin.
assert_query "an origin's form factors add up to the origin" "
    SELECT countIf(abs(s - 1) > 0.02) / count() < 0.02 FROM (
        SELECT origin, sum(arraySum(first_contentful_paint.density)) AS s
        FROM \`$DB\`.crux_origins
        WHERE $NEWEST AND form_factor != '' AND length(first_contentful_paint.density) > 0
        GROUP BY origin)"
assert_query "histogram bins ascend" "
    SELECT countIf(arraySort(largest_contentful_paint.start) != largest_contentful_paint.start) = 0
    FROM \`$DB\`.crux_origins WHERE $NEWEST"
# The oldest months have only four metrics; asserting LCP exists everywhere would fail on them.
# "or the era is not loaded yet", because the backfill runs newest first and those months are the
# last to arrive - without that this fails for the whole of a 107-month run and means nothing.
assert_query "the oldest era has FCP and no LCP" "
    SELECT count() = 0
        OR (countIf(length(first_contentful_paint.density) > 0) > 0
            AND countIf(length(largest_contentful_paint.density) > 0) = 0)
    FROM \`$DB\`.crux_origins WHERE month < toDate('2019-09-01')"
assert_query "origins are origins, not URLs with paths" "
    SELECT countIf(countSubstrings(origin, '/') != 2) / count() < 0.001
    FROM \`$DB\`.crux_origins WHERE $NEWEST"
monitor_finish
