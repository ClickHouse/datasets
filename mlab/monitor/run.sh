#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows mlab_daily_stats 100000000
assert_min_rows mlab_files 10000

assert_query "the table holds what the ledger says was inserted" "
    SELECT (SELECT count() FROM \`$DB\`.mlab_daily_stats)
         = (SELECT sum(rows_loaded) FROM \`$DB\`.mlab_files FINAL)"
assert_query "an object appears once in the ledger" "
    SELECT count() = uniqExact(key) FROM \`$DB\`.mlab_files FINAL"
assert_query "the coarse scopes are all loaded" "
    SELECT countIf(scope NOT IN (SELECT DISTINCT scope FROM \`$DB\`.mlab_files FINAL)) = 0 FROM (
        SELECT arrayJoin(['continent','country','region','asn']) AS scope)"
# The bucket is a full cross product of geography and AS, so 'scope' is derived from the object
# path. These assert that the derivation agrees with the identity fields inside the JSON - if the
# path parsing ever slips by one component, every row still looks plausible on its own.
assert_query "the scope derived from the path matches the row's own fields" "
    SELECT countIf(scope LIKE '%asn%' AND asn = 0) = 0
       AND countIf(scope NOT LIKE '%asn%' AND asn != 0) = 0
       AND countIf(scope IN ('country','country_asn') AND country_code = '') = 0
       AND countIf(scope IN ('region','region_asn') AND region_code = '') = 0
       AND countIf(scope IN ('city','city_asn') AND city = '') = 0
    FROM \`$DB\`.mlab_daily_stats"
assert_query "the scope id matches the fields it was built from" "
    SELECT countIf(scope = 'country' AND scope_id != country_code) = 0
       AND countIf(scope = 'region' AND scope_id != region_code) = 0
       AND countIf(scope = 'asn' AND scope_id != toString(asn)) = 0
       AND countIf(scope = 'city' AND scope_id != region_code || '/' || city) = 0
    FROM \`$DB\`.mlab_daily_stats"
assert_query "a scope, day and bucket appear once" "
    SELECT count() = uniqExact((scope_id, date, bucket_min)) FROM \`$DB\`.mlab_daily_stats
    WHERE scope = 'continent'"

# Eight buckets, half a decade apart, in Mbit/s. If they ever read as log10 values the maximum
# collapses from 5623 to under 4 and every speed in the table is still plausible.
assert_query "the buckets are the eight M-Lab publishes, in Mbit/s" "
    SELECT uniqExact(bucket_min) = 8 AND max(bucket_max) > 5000 FROM \`$DB\`.mlab_daily_stats"
assert_query "buckets are the right way round" "
    SELECT countIf(bucket_max <= bucket_min) = 0 FROM \`$DB\`.mlab_daily_stats"
assert_query "quartiles are ordered" "
    SELECT countIf(download_Q25 > download_MED OR download_MED > download_Q75
                OR download_Q75 > download_MAX OR download_MIN > download_Q25) = 0
    FROM \`$DB\`.mlab_daily_stats"
assert_query "the day's figures are identical across that day's buckets" "
    SELECT countIf(n != 1) = 0 FROM (
        SELECT scope_id, date, uniqExact(download_MED) AS n FROM \`$DB\`.mlab_daily_stats
        WHERE scope = 'continent' GROUP BY scope_id, date
        SETTINGS max_bytes_before_external_group_by = 3000000000)"
assert_query "bucket sample counts sum to the day's total" "
    SELECT countIf(abs(s - any_day) > greatest(1, any_day * 0.001)) = 0 FROM (
        SELECT scope_id, date, sum(dl_samples_bucket) AS s, any(dl_samples_day) AS any_day
        FROM \`$DB\`.mlab_daily_stats WHERE scope = 'continent' GROUP BY scope_id, date)"
assert_query "speeds are positive and below a terabit" "
    SELECT min(download_MED) >= 0 AND max(download_MAX) < 1000000 FROM \`$DB\`.mlab_daily_stats"
# quantile, not quantileExact: an exact median keeps every value of a column of hundreds of
# millions of rows and went past the harness's 8 GB cap. The question is whether the units are
# milliseconds or seconds, and an approximate median answers it just as well.
assert_query "round-trip times are milliseconds, not seconds" "
    SELECT quantile(0.5)(download_minRTT_MED) BETWEEN 1 AND 1000 FROM \`$DB\`.mlab_daily_stats
    WHERE download_minRTT_MED > 0"
assert_query "dates fall inside the pipeline's published span" "
    SELECT min(date) >= toDate('2019-01-01') AND max(date) <= today() FROM \`$DB\`.mlab_daily_stats"
assert_query "continent codes are the seven" "
    SELECT countIf(scope = 'continent' AND scope_id NOT IN ('AF','AN','AS','EU','NA','OC','SA')) = 0
    FROM \`$DB\`.mlab_daily_stats"
monitor_finish
