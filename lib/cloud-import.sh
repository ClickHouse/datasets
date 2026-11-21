#!/usr/bin/env bash
# Copying a table out of a ClickHouse Cloud service into the collection.
#
# Several datasets here are renderings that the adsb.exposed pipeline already produces and keeps on
# one Cloud service: the planes and AIS feeds, and Mercator-projected copies of OSM, FIRMS, GLM,
# ISD, GHCNh and Flickr. Each has a loader that builds it from the original upstream source, and
# each of those takes days to weeks. When the parsed result already exists, copying it is the
# sensible way to fill the table, and the upstream loader stays for keeping it current.
#
# Usage:
#
#     source "$REPO_ROOT/lib/cloud-import.sh"
#     CLOUD_PREFIX=ADSB                     # reads ADSB_CH_HOST / _USER / _PASSWORD from config.env
#     cloud_require
#     cloud_copy <src table> <dst table> <key expression> <bounds sample table> [chunks] [filter]
#
# The credentials travel in the environment, never as an argument and never inside SQL: an
# argument is visible in `ps`, and a remoteSecure(...) call carrying them would be written verbatim
# into system.query_log on the writer.

CLOUD_DB="${CLOUD_DB:-default}"

cloud_require() {
    local p="${CLOUD_PREFIX:?CLOUD_PREFIX is not set}" v
    for v in "${p}_CH_HOST" "${p}_CH_USER" "${p}_CH_PASSWORD"; do
        [ -n "${!v:-}" ] || die "$v is not set (see config.env)"
    done
}

cloud_client() {
    local p="${CLOUD_PREFIX:?}" h u pw
    h="${p}_CH_HOST"; u="${p}_CH_USER"; pw="${p}_CH_PASSWORD"
    CLICKHOUSE_PASSWORD="${!pw}" clickhouse client \
        --host "${!h}" --secure --user "${!u}" \
        --receive_timeout 86400 --send_timeout 86400 "$@"
}

# cloud_cond <key> <lo> <hi> <is last>
# Half-open except at the top, so no row belongs to two slices.
cloud_cond() {
    local key="$1" lo="$2" hi="$3" last="$4" c
    c="$key >= $lo"
    [ "$last" = 1 ] || c="$c AND $key < $hi"
    printf '%s' "$c"
}

# cloud_bounds <sample table> <key> <chunks> <cache file> [filter]
# Chunk boundaries on the source's own sort key, so every slice is a primary key range. The keys
# in question - a Morton curve over Web Mercator, or an identifier - are all heavily skewed, so
# the boundaries are quantiles rather than an even split of the value space. They are computed
# from a sample table where one exists, which is a hundred times cheaper and representative by
# construction.
cloud_bounds() {
    local sample="$1" key="$2" n="$3" f="$4" filter="${5:-1}" levels i
    [ ! -s "$f" ] || { cat "$f"; return 0; }
    levels=""
    for (( i = 1; i < n; i++ )); do
        levels="$levels${levels:+,}$(awk -v a="$i" -v b="$n" 'BEGIN{printf "%.10f", a/b}')"
    done
    log "computing $((n - 1)) chunk boundaries from $sample"
    cloud_client --query "SELECT toUInt64(arrayJoin(quantiles($levels)($key))) FROM \`$CLOUD_DB\`.\`$sample\` WHERE $filter FORMAT TSV" > "$f".tmp \
        || { rm -f "$f".tmp; return 1; }
    [ -s "$f".tmp ] || { rm -f "$f".tmp; return 1; }
    mv "$f".tmp "$f"
    cat "$f"
}

# cloud_slice <src> <dst> <key> <index> <lo> <hi> <is last> <marks dir> <filter>
# Append-only: it never deletes. See cloud_copy for why that matters.
cloud_slice() {
    local src="$1" dst="$2" key="$3" i="$4" lo="$5" hi="$6" last="$7" marks="$8" filter="$9" cond want got
    cond="$(cloud_cond "$key" "$lo" "$hi" "$last")"

    want="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$src\` WHERE $filter AND $cond")" || return 1
    [ -n "$want" ] || return 1
    if [ "$want" = 0 ]; then touch "$marks/$i"; return 0; fi

    cloud_client --query "SELECT * FROM \`$CLOUD_DB\`.\`$src\` WHERE $filter AND $cond FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$dst\` FORMAT Native" || return 1

    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")" || return 1
    # A slice is allowed to be a few rows out, and the reason is not sloppiness. Both sides derive
    # the key from the same lat/lon with the same expression, but ClickHouse is free to evaluate
    # `toUInt32(4294967295 * ...)` to a value one unit apart on either machine, and a row whose
    # Morton value sits exactly on a boundary then belongs to this slice on one side and to its
    # neighbour on the other. The row is copied either way - it is counted in the wrong bucket, not
    # lost. Measured on planes_sample100: 3, 25 and 115 rows out of ~100 million per slice.
    #
    # A dropped connection loses far more than that, so the gap is still worth failing on when it
    # is large. And it is not the real guarantee: cloud_copy compares the totals exactly at the
    # end, which no amount of boundary drift can satisfy if a slice is genuinely short.
    local slack=$(( want / 100000 + 1000 ))
    if [ "$got" != "$want" ]; then
        local diff=$(( got > want ? got - want : want - got ))
        [ "$diff" -le "$slack" ] || { warn "$dst slice $i: copied $got rows, the source has $want"; return 1; }
        log "$dst slice $i: $got rows against the source's $want, within boundary slack"
    fi
    touch "$marks/$i"
}

# cloud_copy <src table> <dst table> <key expression> <bounds sample> [chunks] [filter]
#
# Two phases, and the separation is the lesson of a load that wedged itself.
#
# A slice interrupted partway leaves rows behind with no mark, and re-running it would duplicate
# them, so its range has to be cleared first. Clearing means a lightweight DELETE, which is a
# mutation over the whole table - and a mutation cannot converge while inserts keep adding parts
# underneath it. Eight slices each issuing one, against a table the other seven were writing to,
# produced five DELETEs stuck at zero rows written after nine minutes and no progress at all.
#
# So every repair happens first, serially, with nothing else running; then the copy is append-only
# and parallel. On a clean first run the repair phase does nothing.
#
# The verification compares our count for a slice against the source's. That only works because
# the key is computed identically on both sides - checked per dataset; the one table whose
# Mercator formula differs from ours is noted where it is used.
cloud_copy() {
    local src="$1" dst="$2" key="$3" sample="$4" n="${5:-32}" filter="${6:-1}"
    local par="${CLOUD_PARALLEL:-4}" bounds=() i lo hi last cond got marks

    mapfile -t bounds < <(cloud_bounds "$sample" "$key" "$n" "$WORK_DIR/$dst.bounds" "$filter") \
        || die "$dst: could not compute bounds"
    bounds=(0 "${bounds[@]}" 18446744073709551615)
    marks="$WORK_DIR/$dst.done.d"; mkdir -p "$marks"
    local total=$(( ${#bounds[@]} - 1 ))

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$marks/$i" ] || continue
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        cond="$(cloud_cond "$key" "${bounds[i]}" "${bounds[i+1]}" "$last")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond")"
        [ "${got:-0}" != 0 ] || continue
        warn "$dst slice $i: $got rows left by an interrupted run, clearing before the copy starts"
        ch_query "DELETE FROM \`$DB\`.\`$dst\` WHERE $cond" || die "$dst slice $i: could not clear the range"
    done

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$marks/$i" ] || continue
        while [ "$(jobs -rp | wc -l)" -ge "$par" ]; do wait -n || true; done
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        ( cloud_slice "$src" "$dst" "$key" "$i" "${bounds[i]}" "${bounds[i+1]}" "$last" "$marks" "$filter" ) &
    done
    wait

    local done_n; done_n="$(find "$marks" -type f | wc -l)"
    [ "$done_n" = "$total" ] || die "$dst: $done_n of $total slices finished; re-run to continue"

    # The guarantee. Slices are disjoint and together cover the whole key space, so if every one
    # of them landed, our total must equal the source's exactly - boundary drift moves rows
    # between slices and cannot change the sum.
    local src_total our_total
    src_total="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$src\` WHERE $filter")" || die "$dst: could not count the source"
    our_total="$(table_rows "$dst")"
    [ "$our_total" = "$src_total" ] || die "$dst: holds $our_total rows against the source's $src_total"
    log "$dst: all $total slices done, $(printf "%'d" "$our_total") rows, exactly matching the source"
}

# cloud_copy_small <src table> <dst table>
# For tables small enough that slicing is pointless - one stream, one count check.
cloud_copy_small() {
    local src="$1" dst="$2" want got
    want="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$src\`")" || die "$dst: could not count the source"
    got="$(table_rows "$dst")"
    [ "$got" = "$want" ] && { log "$dst: already has all $want rows"; return 0; }
    [ "$got" = 0 ] || die "$dst has $got rows against the source's $want; truncate it to re-copy"
    cloud_client --query "SELECT * FROM \`$CLOUD_DB\`.\`$src\` FORMAT Native" \
        | ch --query "INSERT INTO \`$DB\`.\`$dst\` FORMAT Native" || die "$dst: copy failed"
    got="$(table_rows "$dst")"
    [ "$got" = "$want" ] || die "$dst: copied $got rows, the source has $want"
    log "$dst: $(printf "%'d" "$got") rows"
}
