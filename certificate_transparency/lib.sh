# ClickHouse's Certificate Transparency crawler writes to the ClickHouse Cloud service in CT_CH_*
# (config.env), database ct_v2. What is there, as of 2026-12-31:
#
#   certificate_log   every entry of every log followed, 75.7 billion rows, 55.9 TiB. LIVE: about 20
#                     million entries an hour. This is the dataset.
#   log_meta          the signed tree head of each log. Live. Copied as certificate_transparency_logs.
#   issuer_cache      the issuers' certificates by hash. Copied as certificate_transparency_issuers.
#   serve_exact, serve_family, cert_entries, domain_index
#                     projections of certificate_log for lookups by domain and serial number, built
#                     once in August 2026 and not fed since (serve_* and cert_entries stop on
#                     2026-08-26, domain_index on 2026-08-11). Not copied:
#                     certificate_transparency_domains is the same idea, built here and kept current.
#   proto_*, search_subset, insert_bench            experiments. Not copied.
#   fetch_errors, shard_allocations, *_build, *_progress, *_audit, *_watermark
#                     the crawler's own bookkeeping. Not copied; nor is certificate_log's
#                     fetcher_hostname, nor cert_san_reversed, which is cert_san spelled backwards.
#
# THE SOURCE IS LIVE IN BOTH DIRECTIONS. The crawler still fills in the past of some logs, so new
# rows arrive for months long gone, and a range it reads again replaces the rows of the first read
# (timestamp_fetched is the version of its ReplacingMergeTree). So the copy is cut by
# timestamp_fetched: history/run.sh takes what was fetched before a cutoff pinned on the first run,
# in units of hours of `timestamp`, and update/run.sh what was fetched since, in windows of
# timestamp_fetched. The two never read the same row and run side by side.
#
# HOW A UNIT IS LOADED (measured 2026-12-31 on ten minutes of the logs, 3.2 million rows):
#
#   copy:   the source sorts. The rows go over the wire in our order with ZSTD, and since that puts
#           the copies of a certificate next to each other, the read takes 23 s and 0.56 GB instead of
#           50 s and 2.6 GB. A sort needs memory at the source, so a unit is read in slices of
#           CT_READ_ROWS rows, each under a memory cap and spilling to disk above half of it.
#   stage:  a table on the writer's local disk with the final table's columns and codecs; it is merged
#           into one part per month, which removes entries read twice, and then checked against the source.
#   attach: ATTACH PARTITION ... FROM copies the finished part to R2 as it is. INSERT ... SELECT would
#           compress everything again and, a block being a part, leave some forty parts per unit.
#
# Repeating any step is harmless: see ct_attach for the entries; the domains are aggregates that do
# not change when the same rows are added twice; and the ledger row is written last.

source "$REPO_ROOT/lib/cloud-import.sh"
CLOUD_PREFIX=CT
CLOUD_DB=ct_v2
CT_WORK_DB="${CT_WORK_DB:-ct_work}"
CT_T=certificate_transparency

CT_COLUMNS="provider, log_id, timestamp, timestamp_fetched, is_precert, cert_issuer, cert_serial, cert_subject, cert_san,
    cert_not_before, cert_not_after, cert_signature_alg, chain_subject, chain_issuer, chain_serial, chain_not_before,
    chain_not_after, chain_signature_alg, leaf_input, extra_data"
CT_KEY="toStartOfHour(timestamp), cert_issuer, cert_serial, is_precert, provider, log_id"

ct_cloud() {
    cloud_client --network_compression_method zstd \
        --max_threads "${CT_CLOUD_THREADS:-4}" --max_memory_usage "${CT_CLOUD_MEMORY:-14000000000}" "$@"
}

# The cutoff between history and update: whichever of the two runs first pins it, an hour back so
# that everything fetched before it has been inserted.
ct_cutoff() {
    ( flock 8
      [ -n "$(state_get cutoff)" ] || state_set cutoff "$(date -u -d '1 hour ago' '+%F %H:00:00')" ) 8>"$STATE_DIR/cutoff.lock"
    state_get cutoff
}

ct_prepare() {
    local t
    ch_query "CREATE DATABASE IF NOT EXISTS \`$CT_WORK_DB\`"
    # Units do not overlap in the sort key, so merging them brings no better compression, only fewer
    # parts, and a merge rewrites everything on R2. 32 GiB leaves a few dozen parts to a month.
    t="$(ch_query "SELECT create_table_query FROM system.tables WHERE database = '$DB' AND name = '$CT_T'")"
    case "$t" in *max_bytes_to_merge_at_max_space_in_pool*) ;; *)
        ch_query "ALTER TABLE \`$DB\`.\`$CT_T\` MODIFY SETTING max_bytes_to_merge_at_max_space_in_pool = 34359738368" \
            --lock_acquire_timeout 30 || warn "could not set the merge limit now (busy)" ;;
    esac
}

# ct_small: the logs' tree heads, and the issuers when there are new ones.
ct_small() {
    local want got
    cloud_client --query "SELECT provider, kind, checked_at, tree_size, sth_timestamp, sth_root_hash, sth_signature, checkpoint_body
                          FROM \`$CLOUD_DB\`.log_meta FINAL FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.certificate_transparency_logs FORMAT Native" || { warn "could not copy the tree heads"; return 1; }
    want="$(cloud_client --query "SELECT uniqExact(sha256) FROM \`$CLOUD_DB\`.issuer_cache")" || return 1
    got="$(ch_query "SELECT uniqExact(sha256) FROM \`$DB\`.certificate_transparency_issuers")" || return 1
    [ "$got" -ge "$want" ] || cloud_client --query "SELECT sha256, der FROM \`$CLOUD_DB\`.issuer_cache FINAL FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.certificate_transparency_issuers FORMAT Native" || { warn "could not copy the issuers"; return 1; }
}

# ct_check <condition>, for either side: distinct entries and a hash over them. DISTINCT, because the
# source has entries twice until it merges them. Only narrow columns: length(leaf_input) makes the
# source read all 36 TiB of it once more, and what a copy can lose is rows, not bytes inside a value.
ct_check_sql() {
    printf '%s' "SELECT count(), sum(h) FROM (
        SELECT DISTINCT cityHash64(provider, log_id, timestamp, cert_issuer, cert_serial, length(cert_san)) AS h
        FROM $1 WHERE $2) FORMAT TSV"
}

# ct_attach <id> <local condition of the unit>
# Moves the finished stage into the table, a month at a time. A marker is written before and after
# each: if an attempt was killed between the two, the part may or may not be in, and then the rows the
# table does not hold are inserted instead, which is right in both cases.
ct_attach() {
    local id="$1" cond="$2" stage="\`$CT_WORK_DB\`.\`$1\`" m="$STATE_DIR/attach.d/$1" p
    mkdir -p "$STATE_DIR/attach.d"
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts
                         WHERE database = '$CT_WORK_DB' AND table = '$id' AND active ORDER BY 1"); do
        [ ! -e "$m.$p.done" ] || continue
        if [ -e "$m.$p.started" ]; then
            warn "$id: an earlier attempt stopped while attaching $p; adding only what is missing"
            ct_insert_missing "$id" "$cond" "$p" || return 1
        else
            touch "$m.$p.started"
            ch_query "ALTER TABLE \`$DB\`.\`$CT_T\` ATTACH PARTITION ID '$p' FROM $stage" || return 1
        fi
        touch "$m.$p.done"
    done
}

# ct_insert_missing <id> <local condition> [<partition>]: the rows of the stage the table does not hold.
ct_insert_missing() {
    local part="1"
    [ -z "${3:-}" ] || part="_partition_id = '$3'"
    ch_query "INSERT INTO \`$DB\`.\`$CT_T\` SELECT * FROM \`$CT_WORK_DB\`.\`$1\`
              WHERE $part AND (provider, log_id) NOT IN (
                  SELECT provider, log_id FROM \`$DB\`.\`$CT_T\` WHERE $part AND ($2))
              SETTINGS max_insert_threads = 1, max_threads = 4, max_block_size = 8192,
                       min_insert_block_size_rows = 0, min_insert_block_size_bytes = 2147483648" </dev/null
}

# ct_stage <id> <source condition> <source rows> <slice column> <from epoch> <to epoch>
# Fills, merges and checks the stage. The slices are equal lengths of <slice column> between the two
# times; they need not hold equal rows, because a sort over the cap spills.
ct_stage() {
    local id="$1" cond="$2" rows="$3" col="$4" a="$5" b="$6" stage="\`$CT_WORK_DB\`.\`$1\`"
    local n=$(( rows / ${CT_READ_ROWS:-1500000} + 1 )) i lo hi want got qf rc p
    [ "$n" -le $(( b - a )) ] || n=$(( b - a ))
    want="$(ct_cloud --query "$(ct_check_sql "\`$CLOUD_DB\`.certificate_log" "$cond")")" || return 1
    [ -n "$want" ] || return 1
    ch_query "DROP TABLE IF EXISTS $stage SYNC $DROP_LIMITS" || return 1
    ch_query "CREATE TABLE $stage AS \`$DB\`.\`$CT_T\` ENGINE = ReplacingMergeTree(timestamp_fetched)
              PARTITION BY toYYYYMM(timestamp) ORDER BY ($CT_KEY)
              SETTINGS disk = 'default', max_bytes_to_merge_at_max_space_in_pool = 1, max_bytes_to_merge_at_min_space_in_pool = 1" || return 1
    qf="$WORK_DIR/$id.sql"
    for (( i = 0; i < n; i++ )); do
        lo=$(( a + (b - a) * i / n )); hi=$(( a + (b - a) * (i + 1) / n ))
        # Through a file: the condition names every log with its range of indexes.
        printf '%s\n' "SELECT $CT_COLUMNS FROM \`$CLOUD_DB\`.certificate_log
            PREWHERE $cond AND $col >= toDateTime64($lo, 3, 'UTC') AND $col < toDateTime64($hi, 3, 'UTC')
            ORDER BY $CT_KEY SETTINGS max_bytes_before_external_sort = 6000000000, max_block_size = 8192 FORMAT Native" > "$qf"
        ct_cloud --queries-file "$qf" \
            | ch --max_insert_threads 1 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 2147483648 \
                 --query "INSERT INTO $stage FORMAT Native"
        rc=$?
        [ "$rc" = 0 ] || { warn "$id: slice $i of $n failed"; rm -f "$qf"; return 1; }
    done
    rm -f "$qf"
    for p in $(ch_query "SELECT DISTINCT partition_id FROM system.parts WHERE database = '$CT_WORK_DB' AND table = '$id' AND active"); do
        ch_query "OPTIMIZE TABLE $stage PARTITION ID '$p' FINAL SETTINGS optimize_throw_if_noop = 1" || return 1
    done
    got="$(ch_query "$(ct_check_sql "$stage" 1)")" || return 1
    if [ "$got" != "$want" ]; then
        # An entry read again while the unit was being copied has a new timestamp_fetched, and may
        # have left the condition. Ask once more before calling it a difference.
        want="$(ct_cloud --query "$(ct_check_sql "\`$CLOUD_DB\`.certificate_log" "$cond")")" || return 1
        [ "$got" = "$want" ] || { warn "$id: staged '$got', the source has '$want' (entries, hash)"; return 1; }
    fi
}

# ct_domains <id>
ct_domains() {
    ch_query "INSERT INTO \`$DB\`.certificate_transparency_domains
        SELECT arrayStringConcat(arrayReverse(splitByChar('.', trimRight(lower(arrayJoin(cert_san)), '.'))), '.') AS name,
               cert_not_after, cert_issuer, cert_serial,
               any(cert_not_before), max(NOT is_precert), min(timestamp), max(timestamp)
        FROM \`$CT_WORK_DB\`.\`$1\` GROUP BY name, cert_not_after, cert_issuer, cert_serial
        HAVING name != ''
        SETTINGS max_threads = 4, max_insert_threads = 1, min_insert_block_size_rows = 20000000, min_insert_block_size_bytes = 4294967296,
                 max_bytes_before_external_group_by = 6000000000" </dev/null
}

# ct_load_unit <kind> <from epoch> <to epoch> <source condition> <local condition> <slice column>
ct_load_unit() {
    local kind="$1" a="$2" b="$3" cond="$4" ours="$5" col="$6" id rows entries t0=$SECONDS
    id="${kind}_$(date -u -d "@$a" +%Y%m%d%H%M)"
    mkdir -p "$STATE_DIR/verified.d"
    # The stage of an earlier attempt is used again, if it is still there.
    if [ ! -e "$STATE_DIR/verified.d/$id" ] || [ "$(ch_query "EXISTS TABLE \`$CT_WORK_DB\`.\`$id\`")" != 1 ]; then
        rm -f "$STATE_DIR/verified.d/$id"
        rows="$(ct_cloud --query "SELECT count() FROM \`$CLOUD_DB\`.certificate_log WHERE $cond")" || return 1
        [ -n "$rows" ] || return 1
        if [ "$rows" = 0 ] && [ "$kind" = update ]; then warn "$id: the source has no rows; is the crawler down?"; return 1; fi
        ct_stage "$id" "$cond" "$rows" "$col" "$a" "$b" || return 1
        printf '%s\n' "$rows" > "$STATE_DIR/verified.d/$id"
    fi
    rows="$(cat "$STATE_DIR/verified.d/$id")"
    entries="$(ch_query "SELECT count() FROM \`$CT_WORK_DB\`.\`$id\`")" || return 1
    ct_attach "$id" "$ours" || { warn "$id: could not attach"; return 1; }
    ct_domains "$id" || { warn "$id: could not add the domains"; return 1; }
    ch_query "INSERT INTO \`$DB\`.certificate_transparency_loads VALUES ('$kind', $a, $b, $rows, $entries, now())" || return 1
    ch_query "DROP TABLE IF EXISTS \`$CT_WORK_DB\`.\`$id\` SYNC $DROP_LIMITS" || true
    rm -f "$STATE_DIR/verified.d/$id" "$STATE_DIR/attach.d/$id".*
    log "$id: $(printf "%'d" "$entries") entries in $(( SECONDS - t0 )) s"
}

ct_load_unit_retrying() {
    local n max="${CT_ATTEMPTS:-5}"
    for (( n = 1; n <= max; n++ )); do
        ct_load_unit "$@" && return 0
        [ "$n" -lt "$max" ] || break
        warn "$1 $(date -u -d "@$2" '+%F %H:%M'): attempt $n failed; again in $(( n * 2 )) minutes"
        sleep $(( n * 120 ))
    done
    return 1
}
