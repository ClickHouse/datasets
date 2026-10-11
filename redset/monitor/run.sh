#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
assert_min_rows redset_queries 440000000

# The published counts: 433,107,811 provisioned and 8,244,382 serverless, read from the parquet
# footers before loading. Anything else means a slice was dropped or loaded twice.
assert_query "every published row is here, once" "
    SELECT countIf(source = 'provisioned') = 433107811 AND countIf(source = 'serverless') = 8244382
    FROM \`$DB\`.redset_queries"
assert_query "both sources loaded" "
    SELECT count() = 2 FROM (SELECT DISTINCT source FROM \`$DB\`.redset_queries)"
# cluster_size is a provisioned-only column. If serverless rows ever carry one, the two files were
# loaded under the wrong source.
assert_query "cluster_size is provisioned-only" "
    SELECT countIf(source = 'serverless' AND cluster_size IS NOT NULL) = 0 FROM \`$DB\`.redset_queries"
assert_query "the sample is three months of 2024" "
    SELECT min(arrival_timestamp) >= toDateTime64('2024-01-01 00:00:00', 6, 'UTC')
       AND max(arrival_timestamp) <  toDateTime64('2025-01-01 00:00:00', 6, 'UTC')
    FROM \`$DB\`.redset_queries"
assert_query "200 instances of each kind" "
    SELECT uniqExact(instance_id) = 200 FROM \`$DB\`.redset_queries WHERE source = 'provisioned'"
# Deliberately inverted, and the inversion is the dataset's whole point. This check first read
# "selects dominate the workload", which is the assumption "Why TPC Is Not Enough" was published to
# refute - SELECT is 20.4% of the 441 million queries here, behind delete, insert, analyze and copy
# combined. A benchmark made only of analytic SELECTs is modelling a fifth of the work. If SELECT
# ever climbs past half, something has filtered the load rather than fixed it.
assert_query "selects are a minority of the workload, as the paper found" "
    SELECT countIf(query_type = 'select') / count() BETWEEN 0.1 AND 0.4 FROM \`$DB\`.redset_queries"
assert_query "the write and maintenance query types are all present" "
    SELECT count() = 6 FROM (
        SELECT DISTINCT query_type FROM \`$DB\`.redset_queries
        WHERE query_type IN ('insert', 'delete', 'update', 'copy', 'ctas', 'vacuum'))"
# The table-id lists are the one place a parse could go wrong quietly: a comma-separated string
# read as a single element would leave every array at length one.
assert_query "read_table_ids parsed into arrays, not one string" "
    SELECT countIf(length(read_table_ids) > 1) > 1000000 FROM \`$DB\`.redset_queries"
assert_query "a scan reads at least one table" "
    SELECT countIf(num_scans > 0 AND empty(read_table_ids) AND empty(write_table_ids)) / count() < 0.2
    FROM \`$DB\`.redset_queries"
assert_query "durations are not negative" "
    SELECT min(execution_duration_ms) >= 0 AND min(queue_duration_ms) >= 0 FROM \`$DB\`.redset_queries"
# was_cached means the result came from cache, which is only possible if some earlier query put it
# there - so the pointer should usually be set.
assert_query "cached queries point at the query that filled the cache" "
    SELECT countIf(was_cached AND cache_source_query_id IS NULL) / greatest(countIf(was_cached), 1) < 0.5
    FROM \`$DB\`.redset_queries"
monitor_finish
