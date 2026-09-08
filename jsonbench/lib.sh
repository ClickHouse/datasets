# JSONBench's billion Bluesky events: 1000 gzipped ndjson files of a million events each, collected
# from Jetstream between 2024-11-21 and 2024-12-04 and published on a public S3 bucket.
# https://github.com/ClickHouse/JSONBench
JSONBENCH_BASE="https://clickhouse-public-datasets.s3.amazonaws.com/bluesky"
JSONBENCH_TOTAL_FILES=1000

# jsonbench_load <table> <first file> <last file>: one server-side INSERT reading the range straight
# from S3. ClickHouse expands {0001..0050} itself, so a batch is a single query rather than fifty.
#
# The files are read a line at a time and the invalid ones dropped, rather than with the native
# JSONAsObject reader, because about one line per million is truncated mid-object at the source - a
# collection artefact, present in the published files. JSONAsObject cannot resynchronise after one:
# tested on a 15-line sample containing a single truncated record, `input_format_allow_errors_ratio`
# kept 2 lines of 15, while filtering on isValidJSON keeps the right 14. Upstream's own loader retries
# with errors allowed, which silently costs far more than the one bad row it is trying to skip.
#
# It costs about 3.5x the wall clock of JSONAsObject (24s vs 7s for two files) - all of it in the cast,
# none in the validation - which is worth paying once for a static dataset.
jsonbench_load() {
    local t="$1" from="$2" to="$3" url
    url="$(printf '%s/file_{%04d..%04d}.json.gz' "$JSONBENCH_BASE" "$from" "$to")"
    ch_query "INSERT INTO \`$DB\`.\`$t\`
        SELECT line::JSON FROM s3('$url', NOSIGN, LineAsString) WHERE isValidJSON(line)" \
        --max_insert_threads 8 --max_threads 8
}
