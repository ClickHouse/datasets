#!/usr/bin/env bash
# Bulk import of the AIS tables from the same ClickHouse Cloud service that holds the planes data,
# so the credentials are the same ADSB_CH_* ones - one service, two datasets.
#
# Unlike adsb, nothing is excluded here: both feeds in the source table may be redistributed.
AIS_CH_DB="${AIS_CH_DB:-default}"

ais_cloud() {
    CLICKHOUSE_PASSWORD="$ADSB_CH_PASSWORD" clickhouse client \
        --host "$ADSB_CH_HOST" --secure --user "$ADSB_CH_USER" \
        --receive_timeout 86400 --send_timeout 86400 "$@"
}

ais_cloud_require() {
    local v
    for v in ADSB_CH_HOST ADSB_CH_USER ADSB_CH_PASSWORD; do
        [ -n "${!v:-}" ] || die "$v is not set (see config.env)"
    done
}

# ais_cloud_slice <source> <dest> <key> <index> <lo> <hi> <is last>
# Append-only; see the note on the two phases in ais_cloud_copy.
ais_cloud_slice() {
    local src="$1" dst="$2" key="$3" i="$4" lo="$5" hi="$6" last="$7" cond want got
    cond="$(ais_cloud_cond "$key" "$lo" "$hi" "$last")"

    want="$(ais_cloud --query "SELECT count() FROM \`$AIS_CH_DB\`.\`$src\` WHERE $cond")" || return 1
    [ -n "$want" ] || return 1
    if [ "$want" = 0 ]; then touch "$AIS_MARKS/$i"; return 0; fi

    ais_cloud --query "SELECT * FROM \`$AIS_CH_DB\`.\`$src\` WHERE $cond FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$dst\` FORMAT Native" || return 1

    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")" || return 1
    [ "$got" = "$want" ] || { warn "$dst slice $i: copied $got rows, the source has $want"; return 1; }
    touch "$AIS_MARKS/$i"
}

ais_cloud_cond() {
    local key="$1" lo="$2" hi="$3" last="$4" c="$key >= $lo"
    [ "$last" = 1 ] || c="$c AND $key < $hi"
    printf '%s' "$c"
}

# ais_cloud_copy <source table> <dest table> <key expression> <sample table for bounds> <chunks>
# Slices on whatever the source is sorted by, so each slice is a primary key range: the Morton
# curve for positions, plain mmsi for the names. Boundaries are quantiles of that key, because
# both are heavily skewed - ships cluster in the Channel and the Malacca Strait, and MMSI prefixes
# are country codes with wildly different fleet sizes. Even splits would give useless chunks.
#
# Repairs run first and serially, then the copy is append-only and parallel: a lightweight DELETE
# is a whole-table mutation and cannot finish while other slices keep inserting. See adsb/cloud.sh,
# where that combination deadlocked a load.
ais_cloud_copy() {
    local src="$1" dst="$2" key="$3" sample="$4" n="${5:-32}" par="${AIS_PARALLEL:-4}"
    local f="$WORK_DIR/$dst.bounds" bounds=() levels i lo hi last cond got

    if [ ! -s "$f" ]; then
        levels=""
        for (( i = 1; i < n; i++ )); do
            levels="$levels${levels:+,}$(awk -v a="$i" -v b="$n" 'BEGIN{printf "%.10f", a/b}')"
        done
        log "computing $((n - 1)) chunk boundaries from $sample"
        ais_cloud --query "SELECT toUInt64(arrayJoin(quantiles($levels)($key))) FROM \`$AIS_CH_DB\`.\`$sample\` FORMAT TSV" > "$f".tmp \
            || { rm -f "$f".tmp; die "$dst: could not compute bounds"; }
        [ -s "$f".tmp ] || die "$dst: empty bounds"
        mv "$f".tmp "$f"
    fi
    mapfile -t bounds < "$f"
    bounds=(0 "${bounds[@]}" 18446744073709551615)
    AIS_MARKS="$WORK_DIR/$dst.done.d"; mkdir -p "$AIS_MARKS"
    local total=$(( ${#bounds[@]} - 1 ))

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$AIS_MARKS/$i" ] || continue
        lo="${bounds[i]}"; hi="${bounds[i+1]}"
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        cond="$(ais_cloud_cond "$key" "$lo" "$hi" "$last")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")"
        [ "${got:-0}" != 0 ] || continue
        warn "$dst slice $i: $got rows left by an interrupted run, clearing before the copy starts"
        ch_query "DELETE FROM \`$DB\`.\`$dst\` WHERE $cond" || die "$dst slice $i: could not clear the range"
    done

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$AIS_MARKS/$i" ] || continue
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        lo="${bounds[i]}"; hi="${bounds[i+1]}"
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        ( ais_cloud_slice "$src" "$dst" "$key" "$i" "$lo" "$hi" "$last" ) &
    done
    wait

    local done_n; done_n="$(find "$AIS_MARKS" -type f | wc -l)"
    [ "$done_n" = "$total" ] || die "$dst: $done_n of $total slices finished; re-run to continue"
    log "$dst: all $total slices done, $(printf "%\'d" "$(table_rows "$dst")") rows"
}
