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

# Settings for the counting queries we run against OUR side.
#
# The writer's memory limit is shared with every other loader on the box and is reached routinely:
# adsb's verification died on it three nights running, once 5h45m into a single count, with the
# server sitting at 126.31 GiB of a 126.31 GiB ceiling. A count needs almost no memory of its own,
# so failing is the wrong response to "the server is momentarily full" - the default is to wait
# five seconds and give up, and ten minutes costs nothing next to re-reading 159 billion rows.
# Fewer threads for the same reason: a smaller query is a smaller share of the problem, and a
# poorer candidate when the overcommit tracker goes looking for something to kill.
CLOUD_COUNT_SETTINGS="SETTINGS max_threads = 8, memory_usage_overcommit_max_wait_microseconds = 600000000"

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

    got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond $CLOUD_COUNT_SETTINGS")" || return 1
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
    #
    # The 0.001% this once allowed was measured on planes_sample100 and did not survive contact
    # with the full table, where drift reached 13,546 rows in 238,127,415 - 0.0057%. Three slices
    # of planes failed on that and the load could not finish, while the rows themselves were fine:
    # 205 came out 5,102 over and 206 5,225 under, and counting the two ranges together gave the
    # source's figure exactly. 0.01% leaves about a factor of two over the worst drift measured
    # and is still only 25,000 rows in a 250-million-row slice - far below what a lost connection
    # costs, which is what this is here to catch.
    local slack=$(( want / 10000 + 1000 ))
    if [ "$got" != "$want" ]; then
        local diff=$(( got > want ? got - want : want - got ))
        [ "$diff" -le "$slack" ] || { warn "$dst slice $i: copied $got rows, the source has $want"; return 1; }
        log "$dst slice $i: $got rows against the source's $want, within boundary slack"
    fi
    # The final check caches a count per slice; this slice's rows have just changed.
    rm -f "$WORK_DIR/$dst.counts.d/$i"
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

    # THE SOURCE IS LIVE. adsb's service is fed continuously by the adsb.exposed pipeline -
    # measured at 21 rows a second into the 1% sample alone, so about 2,000 a second into the
    # full table. A copy that takes days therefore finishes against a source that has moved on,
    # and the exact-total check below can never be satisfied: planes_sample100 came out
    # 2,862,478 rows short, which is 1.54 days of ingest and exactly the age of its slices.
    # Nothing was lost; the question was unanswerable.
    #
    # So a copy is pinned to a WATERMARK. CLOUD_WATERMARK names a monotonic column - `time` for
    # adsb - and the ceiling is taken once, from the source, and then applied to every slice and
    # to both sides of every count. It is written next to the marks and REUSED BY A RESUMED RUN,
    # which is the part that matters: slices copied on Friday and slices copied on Monday have to
    # share one ceiling or the totals cannot agree.
    #
    # THE WATERMARK BOUNDS THE QUESTION, NOT THE COPY. Slices still take everything in their
    # range, because the alternative is worse: a slice copied today under a ceiling of Friday
    # would hold three days less than its neighbours, and adsb's update seeds its ledger from
    # "dates present in planes" - so a date present in most of the key space and missing from
    # one slice would be recorded as loaded and never filled. The update's own comment calls
    # that hole "permanent and silent".
    #
    # Instead both COUNTS are taken under the watermark. Slices are disjoint and cover the key
    # space, and every slice ran after the watermark, so each one necessarily holds every row
    # below it - the two sides must then agree exactly. Rows above the watermark are extra,
    # ragged, and the business of the incremental update rather than of this check.
    #
    # Without CLOUD_WATERMARK the behaviour is exactly as before, for sources that do not move.
    local wm_col="${CLOUD_WATERMARK:-}" wm_file="$WORK_DIR/$dst.watermark" wm=""
    if [ -n "$wm_col" ]; then
        if [ -s "$wm_file" ]; then
            wm="$(cat "$wm_file")"
            log "$dst: verifying against the pinned watermark $wm_col <= '$wm'"
        else
            # A fresh copy pins at the source's current maximum. A copy already under way must
            # be given a watermark that PRECEDES its earliest slice, by writing the file.
            wm="$(cloud_client --query "SELECT max($wm_col) FROM \`$CLOUD_DB\`.\`$src\`")" \
                || die "$dst: could not read the watermark from the source"
            [ -n "$wm" ] || die "$dst: the source returned an empty watermark"
            mkdir -p "$WORK_DIR"; printf '%s' "$wm" > "$wm_file"
            log "$dst: pinned verification at $wm_col <= '$wm'"
        fi
    fi

    mapfile -t bounds < <(cloud_bounds "$sample" "$key" "$n" "$WORK_DIR/$dst.bounds" "$filter") \
        || die "$dst: could not compute bounds"
    bounds=(0 "${bounds[@]}" 18446744073709551615)
    marks="$WORK_DIR/$dst.done.d"; mkdir -p "$marks"
    local total=$(( ${#bounds[@]} - 1 ))

    for (( i = 0; i < total; i++ )); do
        [ ! -e "$marks/$i" ] || continue
        last=0; [ "$i" -eq $(( total - 1 )) ] && last=1
        cond="$(cloud_cond "$key" "${bounds[i]}" "${bounds[i+1]}" "$last")"
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond $CLOUD_COUNT_SETTINGS")"
        [ "${got:-0}" != 0 ] || continue
        warn "$dst slice $i: $got rows left by an interrupted run, clearing before the copy starts"
        # mutations_sync = 2 IS LOAD-BEARING. Without it the statement returns when the
        # mutation is SUBMITTED, not when it has been applied - the server's default is 0 -
        # and the copy phase below then re-inserts the slice while the old rows are still
        # being removed. The result is whole-row duplicates: adsb's planes ended up with
        # 13,213 surplus rows that way, 6,070 of them on a single date, and the per-slice
        # count check reported the slice as SHORT while the table was over. "Serially, with
        # nothing else running" is about submission; it was never about completion.
        #
        # ALTER TABLE ... DELETE rather than DELETE FROM: the lightweight form leaves a
        # `_row_exists` column behind on every part it touches, which every later count()
        # on a 159-billion-row table then pays for.
        ch_query "ALTER TABLE \`$DB\`.\`$dst\` DELETE WHERE $cond SETTINGS mutations_sync = 2" \
            || die "$dst slice $i: could not clear the range"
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
    local wm_cond=""; [ -n "$wm" ] && wm_cond=" AND $wm_col <= '$wm'"
    local src_file="$WORK_DIR/$dst.src_total"
    if [ -s "$src_file" ]; then
        src_total="$(cat "$src_file")"
    else
        src_total="$(cloud_client --query "SELECT count() FROM \`$CLOUD_DB\`.\`$src\` WHERE $filter$wm_cond")" || die "$dst: could not count the source"
        [ -n "$src_total" ] || die "$dst: the source returned no count"
        printf '%s' "$src_total" > "$src_file"
    fi
    # Count OUR side under the watermark too. Without this the comparison is still against a
    # moving target: the source is pinned and we are not, so any row that arrived after the
    # watermark - and a resumed copy will have picked some up - counts on one side only.
    #
    # SLICE BY SLICE, AND KEEP EVERY ANSWER. Asking for the whole table in one statement means
    # one query reading `time` for every row in it, which on planes is 159 billion rows off
    # object storage: between six and seventeen hours depending on what else the writer is
    # doing, and all of it lost if the server reaches its shared memory limit at any point in
    # that window. It did, three nights running - the limit is reached by whatever else is
    # loading, so the count is never at fault and never safe either. The work is identical
    # sliced up, but a failure then costs one slice instead of a night, and the next attempt
    # pays only for what is missing. cloud_slice drops a slice's cached count when it recopies
    # it, so the cache cannot outlive the rows it describes.
    if [ -n "$wm" ]; then
        local counts="$WORK_DIR/$dst.counts.d" c i_ last_ cond_
        mkdir -p "$counts"
        our_total=0
        for (( i_ = 0; i_ < total; i_++ )); do
            if [ -s "$counts/$i_" ]; then
                c="$(cat "$counts/$i_")"
            else
                last_=0; [ "$i_" -eq $(( total - 1 )) ] && last_=1
                cond_="$(cloud_cond "$key" "${bounds[i_]}" "${bounds[i_+1]}" "$last_")"
                c="$(ch_query "SELECT count() FROM \`$DB\`.\`$dst\` WHERE $cond_$wm_cond $CLOUD_COUNT_SETTINGS")" \
                    || die "$dst: could not count our side of slice $i_"
                [ -n "$c" ] || die "$dst: slice $i_ returned no count"
                printf '%s' "$c" > "$counts/$i_"
            fi
            our_total=$(( our_total + c ))
        done
    else
        our_total="$(table_rows "$dst")"
    fi
    # A REPAIRED SLICE CANNOT COME OUT EXACT, and the reason is the same key divergence the
    # per-slice slack above allows for. `mercator_x` and `mercator_y` are MATERIALIZED on our
    # side, so our server recomputes them from lat and lon rather than storing what the source
    # sent, and the two evaluations of `toUInt32(4294967295 * ...)` disagree for a small set of
    # rows. The repair then deletes by OUR key and the copy re-inserts everything the SOURCE
    # calls that slice, so every row the two disagree about is stored a second time. Nothing can
    # be done about that from here: no range over our key can name the set of rows the source
    # will send.
    #
    # Measured on adsb's planes, 2026-11-29. Bucketing the key on both sides showed 43,719 rows
    # in buckets where we hold more and 16,960 in buckets where we hold fewer - rows moving both
    # ways, which is divergence rather than loss - for a net 26,759 in 159,063,506,250, or
    # 1.7e-7. That net is exactly 13,213 + 13,546: the drift of the seven slices repaired on
    # 2026-11-24 plus the drift of slice 490, repaired on 2026-11-27.
    #
    # So the totals are compared to a tolerance rather than exactly. It is a millionth plus a
    # thousand rows, which an accumulation of repairs stays far below and the thing this check
    # exists to catch - a slice that never landed - exceeds by three orders of magnitude, a slice
    # here being 100 to 300 million rows. The per-slice checks remain exact to their own slack.
    if [ "$our_total" != "$src_total" ]; then
        local diff=$(( our_total > src_total ? our_total - src_total : src_total - our_total ))
        local tol=$(( src_total / 1000000 + 1000 ))
        [ "$diff" -le "$tol" ] \
            || die "$dst: holds $our_total rows against the source's $src_total"
        warn "$dst: holds $our_total rows against the source's $src_total, $diff apart; within the tolerance for key divergence across repaired slices"
    fi
    # The counts described this table at this moment; anything appended later makes them lies.
    rm -rf "$WORK_DIR/$dst.counts.d" "$WORK_DIR/$dst.src_total"
    log "$dst: all $total slices done, $(printf "%'d" "$our_total") rows, matching the source${wm:+ as of $wm}"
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
