#!/usr/bin/env bash
# Bulk import of the planes tables from the ClickHouse Cloud service that the adsb.exposed pipeline
# writes to. This is how the dataset is populated; `lib.sh` is the incremental path that keeps it
# current from the upstream archives afterwards.
#
# Why not re-scrape: the service already holds the parsed, deduplicated result of years of
# adsb.lol dailies and ADS-B Exchange monthlies - 385 billion rows - and re-deriving that from the
# JSON traces would take months of downloading.
#
# airplanes.live is excluded from every table. We are not permitted to offer bulk access to it;
# the other three sources, including the empty one (the pre-2024-04 archive, which predates the
# data_source column), are fine. The exclusion is a WHERE on an Enum8 column, so it is applied at
# the source and those rows never cross the network.

ADSB_CH_DB="${ADSB_CH_DB:-default}"
ADSB_EXCLUDE="data_source != 'airplanes.live'"

# adsb_cloud [client options] - clickhouse client against the source service.
# The password goes through the environment: as an argument it would show up in `ps`, and inside a
# remoteSecure(...) call it would be recorded in system.query_log on the writer.
adsb_cloud() {
    CLICKHOUSE_PASSWORD="$ADSB_CH_PASSWORD" clickhouse client \
        --host "$ADSB_CH_HOST" --secure --user "$ADSB_CH_USER" \
        --receive_timeout 86400 --send_timeout 86400 "$@"
}

adsb_cloud_require() {
    local v
    for v in ADSB_CH_HOST ADSB_CH_USER ADSB_CH_PASSWORD; do
        [ -n "${!v:-}" ] || die "$v is not set (see config.env)"
    done
}

# adsb_cloud_bounds <source table> <chunks> <state file>
# Chunk boundaries on the source's own sort key, so every slice is a primary key range and nothing
# scans the table twice. The key is mortonEncode(mercator_x, mercator_y), which is wildly
# non-uniform - aircraft cluster over Europe and North America and the oceans are empty - so even
# splitting of the 2^64 space would give chunks differing by orders of magnitude. The boundaries
# are quantiles instead, computed from the 1% sample table, which is 100x cheaper to read and
# representative by construction.
adsb_cloud_bounds() {
    local src="$1" n="$2" f="$3" sample levels i
    [ ! -s "$f" ] || { cat "$f"; return 0; }
    case "$src" in
        *_sample100) sample="$src" ;;
        *_sample10)  sample="$src" ;;
        *)           sample="planes_mercator_sample100" ;;
    esac
    levels=""
    for (( i = 1; i < n; i++ )); do
        levels="$levels${levels:+,}$(awk -v a="$i" -v b="$n" 'BEGIN{printf "%.10f", a/b}')"
    done
    log "computing $((n - 1)) chunk boundaries from $sample"
    adsb_cloud --query "
        SELECT toUInt64(arrayJoin(quantiles($levels)(mortonEncode(mercator_x, mercator_y))))
        FROM \`$ADSB_CH_DB\`.\`$sample\` WHERE $ADSB_EXCLUDE FORMAT TSV" > "$f".tmp || { rm -f "$f".tmp; return 1; }
    [ -s "$f".tmp ] || { rm -f "$f".tmp; return 1; }
    mv "$f".tmp "$f"
    cat "$f"
}

# adsb_cloud_slice <source> <dest> <index> <lo> <hi> <is last>
# One slice: count it at the source, stream it, check the count, mark it done. Append-only - it
# never deletes anything, which is the whole point (see the repair phase below). Marks are one
# file per slice rather than lines in a ledger so concurrent slices never have to lock.
adsb_cloud_slice() {
    local src="$1" dst="$2" i="$3" lo="$4" hi="$5" last="$6" cond want got
    cond="$(adsb_cloud_cond "$lo" "$hi" "$last")"

    want="$(adsb_cloud --query "SELECT count() FROM \`$ADSB_CH_DB\`.\`$src\` WHERE $ADSB_EXCLUDE AND $cond")" || return 1
    [ -n "$want" ] || return 1
    if [ "$want" = 0 ]; then touch "$ADSB_MARKS/$i"; return 0; fi

    adsb_cloud --query "SELECT * FROM \`$ADSB_CH_DB\`.\`$src\` WHERE $ADSB_EXCLUDE AND $cond FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$dst\` FORMAT Native" || return 1

    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")" || return 1
    [ "$got" = "$want" ] || { warn "$dst slice $i: copied $got rows, the source has $want"; return 1; }
    touch "$ADSB_MARKS/$i"
}

adsb_cloud_cond() {
    local lo="$1" hi="$2" last="$3" c="mortonEncode(mercator_x, mercator_y) >= $lo"
    [ "$last" = 1 ] || c="$c AND mortonEncode(mercator_x, mercator_y) < $hi"
    printf '%s' "$c"
}

# adsb_cloud_copy <source table> <dest table> <chunks>
# Two phases, and the separation is the lesson of a load that wedged itself.
#
# A slice interrupted partway leaves rows behind with no mark, and re-running it would duplicate
# them, so the range has to be cleared first. Clearing means a lightweight DELETE, which is a
# mutation over the whole table - and a mutation cannot converge while inserts keep adding parts
# underneath it. Eight slices each issuing one, against a table being written to by the other
# seven, produced five DELETEs stuck at zero rows written after nine minutes and no progress at
# all. So: every repair happens first, serially, with nothing else running; then the copy itself
# is append-only and parallel. On a clean first run the repair phase does nothing.
adsb_cloud_copy() {
    local src="$1" dst="$2" n="${3:-64}" par="${ADSB_PARALLEL:-4}" bounds=() i lo hi last cond got
    mapfile -t bounds < <(adsb_cloud_bounds "$src" "$n" "$WORK_DIR/$dst.bounds") || die "$dst: could not compute bounds"
    bounds=(0 "${bounds[@]}" 18446744073709551615)
    ADSB_MARKS="$WORK_DIR/$dst.done.d"; mkdir -p "$ADSB_MARKS"
    local total=$(( ${#bounds[@]} - 1 ))

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$ADSB_MARKS/$i" ] || continue
        lo="${bounds[i]}"; hi="${bounds[i+1]}"
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        cond="$(adsb_cloud_cond "$lo" "$hi" "$last")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")"
        [ "${got:-0}" != 0 ] || continue
        warn "$dst slice $i: $got rows left by an interrupted run, clearing before the copy starts"
        ch_query "DELETE FROM \`$DB\`.\`$dst\` WHERE $cond" || die "$dst slice $i: could not clear the range"
    done

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$ADSB_MARKS/$i" ] || continue
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        lo="${bounds[i]}"; hi="${bounds[i+1]}"
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        ( adsb_cloud_slice "$src" "$dst" "$i" "$lo" "$hi" "$last" ) &
    done
    wait

    local done_n; done_n="$(find "$ADSB_MARKS" -type f | wc -l)"
    [ "$done_n" = "$total" ] || die "$dst: $done_n of $total slices finished; re-run to continue"
    log "$dst: all $total slices done, $(printf "%\'d" "$(table_rows "$dst")") rows"
}
