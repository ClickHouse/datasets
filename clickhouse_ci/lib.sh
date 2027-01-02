# ClickHouse's CI writes its results to the ClickHouse Cloud service in CI_CH_* (config.env), table
# default.checks: 40.7 billion rows on 2027-01-01, growing by 5 to 10 million an hour.
#
# HOW IT IS COPIED. A job inserts its rows when it ends, with the times its tests started, so rows arrive up
# to hours late, and the source has no column with the time of the insert. But it only ever grows. So
# ci_sync counts the rows of every job (pull request, commit, workflow, check) in a range of time
# on both sides, and copies the jobs we have fewer rows of. That is the backfill (a range we have
# nothing of), the hourly update (the last three days), and the repair of an interrupted run, which
# is simply the same range once more: nothing has to be deleted and there is no ledger.
#
# About 0.7% of the rows are exact duplicates at the source. They are kept, and so rows are compared as a
# multiset where a job is there in part.
#
# ONLY PUBLIC REPOSITORIES. The source also holds 361,000 rows of private ones. The list says what
# may be copied rather than what may not, so that another private repository does not get here by itself.
# The empty name is that of 684,000 rows of performance tests, all about pull requests of ClickHouse/ClickHouse.
CI_PUBLIC="base_repo IN ('ClickHouse/ClickHouse', 'ClickHouse/clickhouse-docs', 'kaynewu/ClickHouse', '')"

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=CI
CI_SRC="\`$CLOUD_DB\`.checks"
CI_T="\`$DB\`.clickhouse_ci_checks"
CI_WORK_DB="${CI_WORK_DB:-ci_work}"

CI_JOB="pull_request_number, commit_sha, workflow_name, check_name"
CI_JOB_TYPES="pull_request_number UInt32, commit_sha String, workflow_name String, check_name String"
CI_KEY="toDate(check_start_time), check_name, test_name, pull_request_number, commit_sha, check_start_time"
CI_COLUMNS="$CI_JOB, check_status, check_duration_ms, check_start_time, test_name, test_status, test_duration_ms,
    report_url, pull_request_url, commit_url, task_url, base_ref, base_repo, head_ref, head_repo, test_context_raw,
    instance_type, instance_id, attributes"
CI_HASH="sipHash128(${CI_COLUMNS/%attributes/toString(attributes)})"
# A part under 1 GiB is packed into one object (infra/writer/config.d/writer.yaml).
CI_INSERT="max_threads = 4, max_insert_threads = 4, min_insert_block_size_rows = 0, min_insert_block_size_bytes = 805306368"

ci_cloud() { cloud_client --network_compression_method zstd --max_threads "${CI_CLOUD_THREADS:-4}" "$@"; }

ci_prepare() { ch_query "CREATE DATABASE IF NOT EXISTS \`$CI_WORK_DB\`"; }

ci_range() { printf 'check_start_time >= toDateTime(%d) AND check_start_time < toDateTime(%d)' "$1" "$2"; }

# ci_short_days: the days we have fewer rows of than the source: start (epoch) and the source's rows.
ci_short_days() {
    local s="$WORK_DIR/days.source" o="$WORK_DIR/days.ours"
    # Ours first: rows that arrive between the two then show up as missing, never the reverse.
    ch_query "SELECT toUnixTimestamp(toStartOfDay(check_start_time)) AS d, count() FROM $CI_T GROUP BY d FORMAT TSV" > "$o" || return 1
    CI_CLOUD_THREADS=8 ci_cloud --query "SELECT toUnixTimestamp(toStartOfDay(check_start_time, 'UTC')) AS d, count()
        FROM $CI_SRC WHERE $CI_PUBLIC GROUP BY d ORDER BY d FORMAT TSV" > "$s" || return 1
    [ -s "$s" ] || { warn "the source returned no days"; return 1; }
    awk -F'\t' -v OFS='\t' 'FILENAME == ARGV[1] { have[$1] = $2; next } $2 > have[$1] + 0 { print $1, $2 }' "$o" "$s"
}

# ci_sync <from epoch> <to epoch>
ci_sync() {
    local a="$1" b="$2" id s short r ours n rows i lo hi pid pids=() ok=1 t0=$SECONDS ext=() only="" list
    id="$(date -u -d "@$a" +%Y%m%d%H%M)"
    s="\`$CI_WORK_DB\`.\`stage_$id\`"; short="\`$CI_WORK_DB\`.\`short_$id\`"; r="$(ci_range "$a" "$b")"
    ch_query "DROP TABLE IF EXISTS $s SYNC $DROP_LIMITS" && ch_query "DROP TABLE IF EXISTS $short SYNC" || return 1
    ch_query "CREATE TABLE $short ($CI_JOB_TYPES, source UInt64, ours UInt64) ENGINE = MergeTree ORDER BY ($CI_JOB) SETTINGS disk = 'default'" || return 1

    # The jobs we have fewer rows of.
    ( set -o pipefail
      ci_cloud --query "SELECT $CI_JOB, count() AS source FROM $CI_SRC WHERE $r AND $CI_PUBLIC GROUP BY $CI_JOB FORMAT Native" \
        | ch --query "INSERT INTO $short SELECT $CI_JOB, source, o.ours
                      FROM input('$CI_JOB_TYPES, source UInt64') AS i
                      LEFT JOIN (SELECT $CI_JOB, count() AS ours FROM $CI_T WHERE $r GROUP BY $CI_JOB) AS o USING ($CI_JOB)
                      WHERE source > o.ours SETTINGS max_threads = 4 FORMAT Native" ) || return 1
    n="$(ch_query "SELECT count() FROM $short")" || return 1
    if [ "$n" = 0 ]; then ch_query "DROP TABLE $short SYNC"; log "$id: nothing new"; return 0; fi
    ours="$(ch_query "SELECT count() FROM $CI_T WHERE $r")" || return 1

    # Their rows, to a table on the local disk. The list of jobs goes along, unless it is everything.
    if [ "$ours" != 0 ]; then
        list="${WORK_DIR:?}/${id:?}.short"
        ch_query "SELECT $CI_JOB FROM $short FORMAT Native" > "$list" || return 1
        ext=(--external --file="$list" --name=short --format=Native --structure="$CI_JOB_TYPES")
        only="AND ($CI_JOB) IN (SELECT $CI_JOB FROM short)"
    fi
    ch_query "CREATE TABLE $s AS $CI_T ENGINE = MergeTree ORDER BY ($CI_KEY) SETTINGS disk = 'default'" || return 1
    # A quarter of the range may well have no rows: the hours of today that are still to come, or 1970.
    for (( i = 0; i < 4; i++ )); do
        lo=$(( a + (b - a) * i / 4 )); hi=$(( a + (b - a) * (i + 1) / 4 ))
        ( set -o pipefail
          ci_cloud --query "SELECT $CI_COLUMNS FROM $CI_SRC WHERE $(ci_range "$lo" "$hi") AND $CI_PUBLIC $only FORMAT Native" "${ext[@]}" \
              | ch --max_insert_threads 1 --min_insert_block_size_rows 4000000 --materialize_skip_indexes_on_insert 0 --throw_if_no_data_to_insert 0 \
                   --query "INSERT INTO $s ($CI_COLUMNS) FORMAT Native" ) &
        pids+=($!)
    done
    for pid in "${pids[@]}"; do wait "$pid" || ok=0; done
    [ "$ok" = 1 ] || { warn "$id: could not read the rows"; return 1; }
    n="$(ch_query "SELECT count() FROM $short AS q LEFT JOIN (SELECT $CI_JOB, count() AS got FROM $s GROUP BY $CI_JOB) AS g USING ($CI_JOB) WHERE g.got < q.source")" || return 1
    [ "$n" = 0 ] || { warn "$id: $n jobs came with fewer rows than were counted"; return 1; }

    # Jobs that are there in part: only the rows we do not have, counting equal ones.
    only="($CI_JOB) IN (SELECT $CI_JOB FROM $short WHERE ours > 0)"
    if [ "$(ch_query "SELECT count() FROM $short WHERE ours > 0")" != 0 ]; then
        ch_query "INSERT INTO $CI_T ($CI_COLUMNS) SELECT $CI_COLUMNS FROM (
                SELECT $CI_COLUMNS, $CI_HASH AS h, row_number() OVER (PARTITION BY h) AS nth FROM $s WHERE $only) AS n
            LEFT JOIN (SELECT $CI_HASH AS h, count() AS have FROM $CI_T WHERE $r AND $only GROUP BY h) AS o USING (h)
            WHERE n.nth > o.have SETTINGS $CI_INSERT" || return 1
    fi
    # And the jobs that are new. Without ORDER BY, which would make it one stream and three times slower; the
    # merges put the parts of a day in order.
    ch_query "INSERT INTO $CI_T ($CI_COLUMNS) SELECT $CI_COLUMNS FROM $s WHERE NOT ($only) SETTINGS $CI_INSERT" || return 1

    n="$(ch_query "SELECT count() FROM $short AS q LEFT JOIN (SELECT $CI_JOB, count() AS got FROM $CI_T WHERE $r GROUP BY $CI_JOB) AS g USING ($CI_JOB) WHERE g.got < q.source")" || return 1
    [ "$n" = 0 ] || { warn "$id: $n jobs are still short"; return 1; }
    rows="$(ch_query "SELECT formatReadableQuantity(count() - $ours) FROM $CI_T WHERE $r")" || return 1
    ch_query "DROP TABLE $s SYNC $DROP_LIMITS" || return 1
    ch_query "DROP TABLE $short SYNC" || return 1
    log "$id: $rows rows up to $(date -u -d "@$b" '+%F %H:%M') in $(( SECONDS - t0 )) s"
}

ci_sync_retrying() {
    local n
    for n in 1 2 3; do
        ci_sync "$@" && return 0
        [ "$n" = 3 ] || sleep $(( n * ${CI_RETRY_SECONDS:-60} ))
    done
    return 1
}

# ci_units <rows>: days (start, rows) on stdin to units (from, to), each of the days of a month that follow
# each other up to that many rows, or of one day if that has more.
ci_units() {
    sort -n | awk -F'\t' -v OFS='\t' -v T="$1" '
        { m = strftime("%Y%m", $1, 1) }
        n && (m != month || $1 != to || n + $2 > T) { print from, to; n = 0 }
        { if (!n) { from = $1; month = m } to = $1 + 86400; n += $2 }
        END { if (n) print from, to }'
}
