# Redset: three months of Amazon Redshift query metadata, published with "Why TPC Is Not Enough:
# An Analysis of the Amazon Redshift Fleet" (VLDB 2024).
# https://github.com/amazon-science/redset
#
# The files live in a public S3 bucket that allows anonymous reads, so ClickHouse pulls them
# straight from there with NOSIGN and nothing is staged on disk. Two files, 441 million rows:
# provisioned/full.parquet is 17 GB and serverless/full.parquet 308 MB.
#
# Licence: CC BY-NC 4.0. That is the second non-commercial dataset in this collection, after
# openintel, and it is handled the same way - the terms ship verbatim in LICENSE-redset.txt and
# the README says so plainly.

REDSET_BUCKET="${REDSET_BUCKET:-https://s3.amazonaws.com/redshift-downloads/redset}"
# Each source is one object, so there is no unit smaller than "all of it". The provisioned file is
# the big one; it is loaded in instance-id ranges so an interrupted run redoes a slice rather than
# the whole 17 GB, and so the insert never has to hold 433 million rows of sort buffer at once.
REDSET_RANGES="${REDSET_RANGES:-20}"

# redset_select <url> <source> <instance predicate>
# The parquet is almost clean already. Two things need doing: the comma-separated table-id strings
# become arrays, and the two 0/1 integers become Bool. Nullable columns stay nullable - a null
# cluster_size on a serverless row means "this does not apply", not zero nodes.
redset_select() {
    local url="$1" src="$2" pred="$3"
    cat <<SQL
SELECT
    '$src' AS source,
    toUInt32(instance_id) AS instance_id,
    arrival_timestamp,
    query_id,
    user_id,
    database_id,
    toNullable(toFloat32(cluster_size)) AS cluster_size,
    toNullable(toFloat32(compile_duration_ms)) AS compile_duration_ms,
    ifNull(queue_duration_ms, 0) AS queue_duration_ms,
    ifNull(execution_duration_ms, 0) AS execution_duration_ms,
    ifNull(feature_fingerprint, '') AS feature_fingerprint,
    ifNull(was_aborted, 0) != 0 AS was_aborted,
    ifNull(was_cached, 0) != 0 AS was_cached,
    cache_source_query_id,
    ifNull(query_type, '') AS query_type,
    toNullable(toUInt32(num_permanent_tables_accessed)) AS num_permanent_tables_accessed,
    toNullable(toUInt32(num_external_tables_accessed)) AS num_external_tables_accessed,
    toNullable(toUInt32(num_system_tables_accessed)) AS num_system_tables_accessed,
    arrayMap(x -> toUInt64OrZero(x),
        arrayFilter(x -> x != '', splitByChar(',', ifNull(read_table_ids, '')))) AS read_table_ids,
    arrayMap(x -> toUInt64OrZero(x),
        arrayFilter(x -> x != '', splitByChar(',', ifNull(write_table_ids, '')))) AS write_table_ids,
    toNullable(toFloat32(mbytes_scanned)) AS mbytes_scanned,
    toNullable(toFloat32(mbytes_spilled)) AS mbytes_spilled,
    ifNull(num_joins, 0) AS num_joins,
    ifNull(num_scans, 0) AS num_scans,
    ifNull(num_aggregations, 0) AS num_aggregations,
    now() AS retrieved_at
FROM s3('$url', NOSIGN, Parquet)
WHERE $pred
SQL
}

# redset_insert <table> <query id> "<SELECT>"
# The same shape as openintel's: a server-side insert that may die halfway with blocks already
# committed, so they are dropped by name on failure, and TOO_MANY_PARTS is a wait rather than a
# failure because it says the table is behind on merges, not that the slice is bad.
redset_insert() {
    local table="$1" qid="$2" select="$3"; shift 3
    local attempt out
    for attempt in 1 2 3 4 5; do
        out="$(ch --query_id "$qid" "$@" --query "INSERT INTO \`$DB\`.\`$table\` $select" 2>&1)" && return 0
        drop_parts_of "$table" "$qid"
        case "$out" in
            *TOO_MANY_PARTS*)
                log "$table is behind on merges; waiting $((attempt * 120))s before retrying"
                sleep $((attempt * 120)) ;;
            *) printf '%s\n' "$out" >&2; return 1 ;;
        esac
    done
    printf '%s\n' "$out" >&2
    return 1
}

# redset_load <table>
# Replaces the table wholesale. Redset is a fixed published snapshot - it does not grow - so this
# runs once and a rerun is a reload rather than an append.
redset_load() {
    local t="$1" s src url lo hi maxid i
    s="$(create_staging "$t")"
    for src in provisioned serverless; do
        url="$REDSET_BUCKET/$src/full.parquet"
        maxid="$(ch_query "SELECT max(instance_id) FROM s3('$url', NOSIGN, Parquet)")" \
            || die "could not read $url"
        log "$src: instance ids 0..$maxid"
        # Ranges rather than one insert: 433 million rows in a single statement is a long way to
        # fall back if the connection drops two hours in.
        i=0
        while [ "$i" -lt "$REDSET_RANGES" ]; do
            lo=$(( (maxid + 1) * i / REDSET_RANGES ))
            hi=$(( (maxid + 1) * (i + 1) / REDSET_RANGES ))
            i=$((i + 1))
            [ "$lo" -lt "$hi" ] || continue
            # Deterministic per slice so a retry's drop_parts_of finds the right parts.
            redset_insert "$s" "redset-$src-$lo-$hi" \
                "$(redset_select "$url" "$src" "instance_id >= $lo AND instance_id < $hi")" \
                || die "$src: instances $lo..$hi failed"
            log "$src: instances $lo..$hi done, $(ch_query "SELECT count() FROM \`$DB\`.\`$s\`") rows so far"
        done
    done
    replace_from_staging "$t" "$s"
}
