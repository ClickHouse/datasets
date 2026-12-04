# PhenoCam - https://phenocam.nau.edu - CC BY 4.0 (the network's fair use policy, 2026-03-03).
#
# Three things the archive offers and one it does not:
#
#   /api/cameras/       every advertised site, one JSON page
#   /api/dailycounts/   images per site per local day, RGB and IR separately - the inventory
#   /webcam/browse/<site>/<Y>/<M>/<D>/      the day's RGB images and settings files, as links
#   /webcam/browse/<site>_IR/<Y>/<M>/<D>/   the same for the infrared exposures
#
# What it does not offer is a directory listing: /data/archive/ is not indexable, and an IR
# image's name cannot be guessed from its RGB twin because the two timestamps differ on some
# cameras (segalittlemountain 2021-01-04: 36 IR images, 31 with an RGB twin of the same name).
# So a day is listed from its browse page, and the inventory says which days to list.
#
# **Progress lives in the table, not in a ledger.** A site-day is pending when dailycounts says
# it has more images than phenocam_images holds, and a unit loads only the files of its month
# that are not already there. A run that dies between the insert and anything else therefore
# leaves nothing to duplicate: the next run sees the rows and skips them by name. That is the
# failure the six ledger-after-insert datasets of 2026-11-14 had, made impossible rather than
# repaired.
#
# A day the archive counts but cannot serve in full - a count with no file behind it - would be
# pending forever, and listed again by every run. Such days are remembered in
# $STATE_DIR/short.d/ with the count that was short, and skipped until the count changes.
PHENOCAM_URL="${PHENOCAM_URL:-https://phenocam.nau.edu}"
PHENOCAM_UA="${PHENOCAM_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
# **The request rate is agreed with PhenoCam, not ours to tune.** Unthrottled, the backfill made
# 350-400 requests a second (an image, its settings file and the day pages, at ~75 MB/s), and on
# 2026-12-02 the network blocked this user agent with 403. They unblocked it on 2026-12-04 on
# condition that we stay in the 10-20 requests a second range - their whole site averages 30-100
# thousand an hour. PHENOCAM_MAX_RPS is that ceiling, with headroom for retries.
#
# It is enforced, not advised: every worker fetches serially, one connection, under curl --rate
# at PHENOCAM_MAX_RPS / PHENOCAM_JOBS, so no setting of PHENOCAM_JOBS can raise the total. Not
# --parallel: curl ignores --rate there.
PHENOCAM_MAX_RPS="${PHENOCAM_MAX_RPS:-12}"
PHENOCAM_JOBS="${PHENOCAM_JOBS:-3}"                 # camera-months loading at once
PHENOCAM_WORKER_RPS=$(( PHENOCAM_MAX_RPS / PHENOCAM_JOBS ))
[ "$PHENOCAM_WORKER_RPS" -ge 1 ] || PHENOCAM_WORKER_RPS=1
[ $(( PHENOCAM_WORKER_RPS * PHENOCAM_JOBS )) -le 20 ] \
    || { echo "phenocam: $PHENOCAM_JOBS jobs x $PHENOCAM_WORKER_RPS/s exceeds the 20 requests a second PhenoCam allows" >&2; exit 1; }
# For smoke tests only - the default is the whole archive. A comma list of sites, and a date
# range of local days.
PHENOCAM_SITES="${PHENOCAM_SITES:-}"
PHENOCAM_FROM="${PHENOCAM_FROM:-1990-01-01}"
PHENOCAM_TO="${PHENOCAM_TO:-2100-01-01}"

# --max-time is not a ceiling under --parallel. On 2026-12-01 at 07:53 the server answered four
# day pages with 504, curl went to retry them, and the four processes then sat in poll() with no
# socket open for 16 h 40 m - every slot of the run blocked and nothing loaded until they were
# killed by hand. So the whole invocation runs under timeout(1): a unit that hits it fails like any
# other, stays pending, and the run moves on. An hour by default; phenocam_fetch_list stretches it
# for a long list, since at a few requests a second a big camera-month is itself over an hour.
PHENOCAM_CURL_CEILING="${PHENOCAM_CURL_CEILING:-3600}"

phenocam_curl() {
    timeout --kill-after=30 "$PHENOCAM_CURL_CEILING" \
        curl -sS --fail --remove-on-error --retry 4 --retry-delay 10 --retry-connrefused --max-time 600 \
             --user-agent "$PHENOCAM_UA" "$@"
}

# phenocam_fetch_list <curl config of url/output pairs> - serially, at this worker's share of the
# agreed rate, under a ceiling of an hour plus twice the time the list takes at that rate
phenocam_fetch_list() {
    local cfg="$1" n
    n="$(grep -c '^url = ' "$cfg" || true)"
    PHENOCAM_CURL_CEILING=$(( 3600 + 2 * n / PHENOCAM_WORKER_RPS )) \
        phenocam_curl --rate "$PHENOCAM_WORKER_RPS/s" -K "$cfg"
}

# phenocam_refresh_inventory - reloads phenocam_cameras and phenocam_daily_counts whole
phenocam_refresh_inventory() {
    local dir="$WORK_DIR/inventory" expected got s o
    rm -rf "$dir"; mkdir -p "$dir"

    phenocam_curl "$PHENOCAM_URL/api/cameras/?format=json&limit=10000" -o "$dir/cameras.json" \
        || die "the cameras API did not answer"
    expected="$(ch_local --query "SELECT JSONExtractUInt(json, 'count') FROM file('$dir/cameras.json', JSONAsString)")"
    got="$(ch_local --query "SELECT length(JSONExtractArrayRaw(json, 'results')) FROM file('$dir/cameras.json', JSONAsString)")"
    [ "${expected:-0}" -gt 1000 ] && [ "$got" = "$expected" ] \
        || die "cameras: the API says $expected sites and returned $got"
    s="$(create_staging phenocam_cameras)"
    ch_insert_local "$s" "
        WITH arrayJoin(JSONExtractArrayRaw(json, 'results')) AS r,
             JSONExtractRaw(r, 'sitemetadata') AS m
        SELECT
            JSONExtractString(r, 'Sitename') AS site,
            JSONExtractFloat(r, 'Lat') AS lat,
            JSONExtractFloat(r, 'Lon') AS lon,
            JSONExtract(r, 'Elev', 'Nullable(Int32)') AS elevation_m,
            JSONExtractBool(r, 'active') AS active,
            JSONExtractInt(r, 'utc_offset') AS utc_offset,
            toDate32OrNull(JSONExtractString(r, 'date_first')) AS date_first,
            toDate32OrNull(JSONExtractString(r, 'date_last')) AS date_last,
            JSONExtractString(r, 'infrared') = 'Y' AS infrared,
            JSONExtractString(m, 'site_description') AS site_description,
            JSONExtractString(m, 'site_type') AS site_type,
            JSONExtractString(m, 'group') AS site_group,
            JSONExtractString(m, 'camera_description') AS camera_description,
            JSONExtractString(m, 'camera_orientation') AS camera_orientation,
            JSONExtractBool(m, 'flux_data') AS flux_data,
            JSONExtractString(m, 'flux_sitenames') AS flux_sitenames,
            JSONExtractString(m, 'dominant_species') AS dominant_species,
            JSONExtractString(m, 'primary_veg_type') AS primary_veg_type,
            JSONExtractString(m, 'secondary_veg_type') AS secondary_veg_type,
            JSONExtractBool(m, 'site_meteorology') AS site_meteorology,
            JSONExtract(m, 'MAT_site', 'Nullable(Float32)') AS mat_site,
            JSONExtract(m, 'MAP_site', 'Nullable(Float32)') AS map_site,
            JSONExtract(m, 'MAT_daymet', 'Nullable(Float32)') AS mat_daymet,
            JSONExtract(m, 'MAP_daymet', 'Nullable(Float32)') AS map_daymet,
            JSONExtract(m, 'MAT_worldclim', 'Nullable(Float32)') AS mat_worldclim,
            JSONExtract(m, 'MAP_worldclim', 'Nullable(Float32)') AS map_worldclim,
            JSONExtractString(m, 'koeppen_geiger') AS koeppen_geiger,
            JSONExtract(m, 'ecoregion', 'Nullable(UInt16)') AS ecoregion,
            JSONExtract(m, 'landcover_igbp', 'Nullable(UInt8)') AS landcover_igbp,
            JSONExtractString(m, 'site_acknowledgements') AS site_acknowledgements,
            parseDateTime64BestEffortOrNull(JSONExtractString(m, 'modified'), 3, 'UTC') AS modified
        FROM file('$dir/cameras.json', JSONAsString)" || die "cameras: the load failed"
    got="$(table_rows "$s")"
    [ "$got" = "$expected" ] || die "cameras: staged $got of $expected"
    replace_from_staging phenocam_cameras "$s"

    # dailycounts: 2.6 million rows in pages of 100,000, fetched in turn
    phenocam_curl "$PHENOCAM_URL/api/dailycounts/?format=json&limit=1" -o "$dir/dc_count.json" \
        || die "the dailycounts API did not answer"
    expected="$(ch_local --query "SELECT JSONExtractUInt(json, 'count') FROM file('$dir/dc_count.json', JSONAsString)")"
    [ "${expected:-0}" -gt 2000000 ] || die "dailycounts: the API says it has $expected rows"
    # The pages are offsets into a live, newest-first list, so a day the API adds while they
    # download shifts every later page by one: the first attempt of this got 2,641,370 rows
    # against a stated 2,641,369, the extra one a row seen twice across a page boundary. Pages
    # are fetched four at a time to keep that window short, the rows are deduplicated by
    # (site, date), and what has to hold is that no day went missing - the distinct count
    # reaching the stated one.
    local struct="results Array(Tuple(local_date String, site String, rgb_count UInt32,
                  rgb_meta_count UInt32, ir_count UInt32, ir_meta_count UInt32))"
    for ((o = 0; o < expected; o += 100000)); do echo "$o"; done \
        | xargs -P 4 -I{} curl -sS --fail --retry 4 --retry-delay 10 --max-time 600 \
              --user-agent "$PHENOCAM_UA" -o "$dir/dc_{}.json" \
              "$PHENOCAM_URL/api/dailycounts/?format=json&limit=100000&offset={}" \
        || die "dailycounts: a page did not download"
    got="$(ch_local --query "SELECT uniqExact(r.site, r.local_date) FROM (SELECT arrayJoin(results) AS r
                             FROM file('$dir/dc_*.json', JSONEachRow, '$struct'))")"
    [ "$got" -ge "$expected" ] || die "dailycounts: the API says $expected rows and the pages hold $got distinct days"
    s="$(create_staging phenocam_daily_counts)"
    ch_insert_local "$s" "
        SELECT r.site AS site, toDate32(r.local_date) AS date,
               r.rgb_count AS rgb_count, r.rgb_meta_count AS rgb_meta_count,
               r.ir_count AS ir_count, r.ir_meta_count AS ir_meta_count
        FROM (SELECT arrayJoin(results) AS r FROM file('$dir/dc_*.json', JSONEachRow, '$struct'))
        WHERE toDate32(r.local_date) <= today()
        LIMIT 1 BY site, date" || die "dailycounts: the load failed"
    log "inventory: $(table_rows phenocam_cameras) cameras, $(printf "%'d" "$(table_rows "$s")") site-days"
    replace_from_staging phenocam_daily_counts "$s"
    rm -rf "$dir"
}

# phenocam_pending_days -> "<site>\t<infrared 0|1>\t<YYYY-MM-DD>\t<count the archive has>"
# Days on which the archive has more images than the table, minus the days remembered as short.
phenocam_pending_days() {
    local sites=""
    [ -z "$PHENOCAM_SITES" ] || sites="AND site IN ('$(sed "s/,/','/g" <<<"$PHENOCAM_SITES")')"
    mkdir -p "$STATE_DIR/short.d"
    ch_query "
        SELECT c.site, c.ir, c.date, c.src
        FROM (SELECT site, date, arrayJoin([(0, rgb_count), (1, ir_count)]) AS p,
                     p.1 AS ir, p.2 AS src
              FROM \`$DB\`.phenocam_daily_counts
              WHERE src > 0 AND date BETWEEN '$PHENOCAM_FROM' AND '$PHENOCAM_TO' $sites) AS c
        LEFT JOIN (SELECT site, toUInt8(infrared) AS ir, toDate32(local_time) AS date, count() AS n
                   FROM \`$DB\`.phenocam_images
                   WHERE local_time BETWEEN '$PHENOCAM_FROM' AND toDateTime('$PHENOCAM_TO') + 86399 $sites
                   GROUP BY ALL) AS i USING (site, ir, date)
        WHERE i.n < c.src
        ORDER BY c.site, c.ir, c.date
        SETTINGS max_memory_usage = 20000000000, join_algorithm = 'grace_hash'" \
    | awk -F'\t' -v OFS='\t' '
        FILENAME == ARGV[1] { short[$1 FS $2 FS $3] = $4; next }   # not FNR == NR: the list is often empty
        !(($1 FS $2 FS $3) in short) || short[$1 FS $2 FS $3] != $4' \
        <(cat "$STATE_DIR"/short.d/*.tsv 2>/dev/null) -
}

# phenocam_units < pending days  ->  "<site> <ir> <YYYY-MM> <day,day,...>" per camera-month
phenocam_units() {
    awk -F'\t' '
        { k = $1 " " $2 " " substr($3, 1, 7)
          if (k != last) { if (last != "") print last, days; last = k; days = substr($3, 9, 2) }
          else days = days "," substr($3, 9, 2) }
        END { if (last != "") print last, days }'
}

# phenocam_load_unit <site> <ir 0|1> <YYYY-MM> <dd,dd,...>
phenocam_load_unit() {
    local site="$1" ir="$2" month="$3" days="$4"
    local unit="${site}_${ir}_${month}" bsite="$site" y="${month%-*}" m="${month#*-}"
    # The run's own directory, not this worker's: update starts its workers through
    # populate/run.sh, and the block marker has to be the one the parent checks.
    local work="${PHENOCAM_RUN_DIR:-$WORK_DIR}"
    local dir="$work/units/$unit" d qid listed wanted got rows="" err offset failed
    [ "$ir" = 1 ] && bsite="${site}_IR"
    [ ! -e "$work/blocked" ] || return 1
    rm -rf "$dir"; mkdir -p "$dir/pages" "$dir/files"

    # 1. the days' browse pages
    : > "$dir/pages.cfg"
    for d in ${days//,/ }; do
        printf 'url = "%s/webcam/browse/%s/%s/%s/%s/"\noutput = "%s/pages/%s.html"\n' \
            "$PHENOCAM_URL" "$bsite" "$y" "$m" "$d" "$dir" "$d" >> "$dir/pages.cfg"
    done
    phenocam_fetch_list "$dir/pages.cfg" 2>"$dir/pages.err" || true
    failed=$(( $(tr ',' '\n' <<<"$days" | wc -l) - $(find "$dir/pages" -name '*.html' -size +1k | wc -l) ))
    if [ "$failed" -gt 0 ]; then
        warn "$unit: $failed day page(s) did not download: $(head -c 300 "$dir/pages.err")"
        if [ "$failed" -ge 5 ] && grep -qE 'error: (403|429|503)' "$dir/pages.err"; then
            touch "$work/blocked"
        fi
        rm -rf "$dir"; return 1
    fi
    { cat "$dir"/pages/*.html | grep -o '/data/archive/[^"]*\.\(jpg\|meta\)' || true; } | sort -u > "$dir/listed"
    listed="$(grep -c '\.jpg$' "$dir/listed" || true)"

    # 2. what the table already holds for this camera-month, by file name
    ch_query "SELECT file FROM \`$DB\`.phenocam_images
              WHERE site = '$site' AND infrared = $ir
                AND local_time >= toDateTime('$month-01') AND local_time < toDateTime('$month-01') + INTERVAL 1 MONTH" \
        | sed 's/\.jpg$//' | sort -u > "$dir/have"
    sed 's/\.\(jpg\|meta\)$/ &/' "$dir/listed" \
        | awk 'FILENAME == ARGV[1] { have[$0] = 1; next }   # not NR == FNR: "have" is often empty
               { n = split($1, p, "/"); if (!(p[n] in have)) print $1 $2 }' "$dir/have" - > "$dir/wanted"
    wanted="$(grep -c '\.jpg$' "$dir/wanted" || true)"

    if [ "$wanted" -gt 0 ]; then
        # 3. the files
        awk -v base="$PHENOCAM_URL" -v out="$dir/files" '
            { n = split($0, p, "/"); printf "url = \"%s%s\"\noutput = \"%s/%s\"\n", base, $0, out, p[n] }' \
            "$dir/wanted" > "$dir/files.cfg"
        phenocam_fetch_list "$dir/files.cfg" \
            2>"$dir/files.err" || true
        got="$(find "$dir/files" -name '*.jpg' -size +0 | wc -l)"
        if [ "$got" -lt "$wanted" ]; then
            warn "$unit: $got of $wanted images downloaded: $(grep -o 'error: [0-9]*' "$dir/files.err" | sort | uniq -c | tr '\n' ' ' || true)"
            # Most of a month refused is the server saying no, not a missing file or two.
            if [ "$wanted" -ge 20 ] && [ $((got * 2)) -lt "$wanted" ] \
               && grep -qE 'error: (403|429|503)' "$dir/files.err"; then
                touch "$work/blocked"
                rm -rf "$dir"; return 1
            fi
        fi

        # 4. one insert; a deterministic id so a half-written attempt is removable by name
        # Minutes, or empty for the sites the cameras API does not list - not 0, which any()
        # over no rows would give, and which would put those images on Greenwich time.
        offset="$(ch_query "SELECT if(count() = 0, '', toString(any(utc_offset) * 60)) FROM \`$DB\`.phenocam_cameras WHERE site = '$site'")"
        qid="phenocam-$unit-$(md5sum "$dir/wanted" | cut -c1-12)"
        drop_parts_of phenocam_images "$qid"
        if ! err="$(python3 -I "$DATASET_DIR/images.py" "$site" "$ir" "$offset" "$dir/files" 2>"$dir/count" \
                    | ch --query_id "$qid" --max_insert_threads 1 --max_insert_block_size 2500 \
                         --min_insert_block_size_rows 0 --min_insert_block_size_bytes 536870912 \
                         --max_memory_usage 20000000000 \
                         --query "INSERT INTO \`$DB\`.phenocam_images
                                  (site, infrared, local_time, utc_offset, file, width, height, bytes, meta, image)
                                  FORMAT RowBinary" 2>&1)"; then
            case "$err" in
                *NO_DATA_TO_INSERT*) ;;
                *) warn "$unit: the insert failed: $(head -c 400 <<<"$err")"
                   drop_parts_of phenocam_images "$qid"; rm -rf "$dir"; return 1 ;;
            esac
        fi
        grep '^skipped ' "$dir/count" | sed "s|^|$unit: |" >&2 || true
        rows="$(tail -1 "$dir/count" | sed -n 's/.*: \([0-9]*\) images.*/\1/p')"
        [ -n "$rows" ] || { warn "$unit: the streamer reported no count"; rm -rf "$dir"; return 1; }
        if [ "$rows" -gt 0 ] && [ "$(inserted_rows "$qid")" != "$rows" ]; then
            warn "$unit: streamed $rows images and the server wrote $(inserted_rows "$qid"); undoing"
            drop_parts_of phenocam_images "$qid"; rm -rf "$dir"; return 1
        fi
    fi

    # 5. days still short of the archive's count are remembered, so they are not listed daily -
    # but only a day whose page has nothing more to give: every image it lists is in the table,
    # and the count is still higher. A day short because one of *our* downloads failed is not
    # that, and remembering it would skip it until its count changed, which for a past day is
    # never. That happened on the first run (NEON.D05.UNDE.DP1.00033 IR 2025-07-28: 1,125 of
    # 1,126 downloaded, a connection reset, and the day filed as short).
    for d in ${days//,/ }; do
        printf '%s-%s\t%s\n' "$month" "$d" \
            "$({ grep -o '/data/archive/[^"]*\.jpg' "$dir/pages/$d.html" || true; } | sort -u | wc -l)"
    done > "$dir/listed_by_day"
    ch_query "
        SELECT c.site, '$ir', c.date, c.src, i.n
        FROM (SELECT site, date, if($ir = 1, ir_count, rgb_count) AS src FROM \`$DB\`.phenocam_daily_counts
              WHERE site = '$site' AND date IN (SELECT toDate32('$month-' || arrayJoin(splitByChar(',', '$days'))))) AS c
        LEFT JOIN (SELECT toDate32(local_time) AS date, count() AS n FROM \`$DB\`.phenocam_images
                   WHERE site = '$site' AND infrared = $ir
                     AND local_time >= toDateTime('$month-01') AND local_time < toDateTime('$month-01') + INTERVAL 1 MONTH
                   GROUP BY date) AS i USING (date)
        WHERE i.n < c.src" \
    | awk -F'\t' -v OFS='\t' 'FILENAME == ARGV[1] { listed[$1] = $2; next }
                              $5 >= listed[$3] { print $1, $2, $3, $4 }' "$dir/listed_by_day" - \
        > "$STATE_DIR/short.d/$unit.tsv"
    [ -s "$STATE_DIR/short.d/$unit.tsv" ] || rm -f "$STATE_DIR/short.d/$unit.tsv"
    log "$unit: ${rows:-0} images loaded ($listed listed, $wanted new, $(cat "$STATE_DIR/short.d/$unit.tsv" 2>/dev/null | wc -l) day(s) still short)"
    rm -rf "$dir"
}

# phenocam_run - the whole job, for populate and update alike
phenocam_run() {
    export PHENOCAM_RUN_DIR="$WORK_DIR"
    rm -f "$WORK_DIR/blocked"
    mkdir -p "$STATE_DIR/short.d"
    [ "${PHENOCAM_INVENTORY:-1}" = 0 ] || phenocam_refresh_inventory   # 0 for smoke tests only
    phenocam_pending_days | phenocam_units > "$WORK_DIR/units.txt"
    local n; n="$(wc -l < "$WORK_DIR/units.txt")"
    log "$n camera-month(s) pending, $(awk '{n += split($4, a, ",")} END {print n + 0}' "$WORK_DIR/units.txt") day(s)"
    if [ "$n" -gt 0 ]; then
        DATASETS_NO_LOCK=1 xargs -P "$PHENOCAM_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit \
            < "$WORK_DIR/units.txt" || true
    fi
    [ ! -e "$WORK_DIR/blocked" ] || die "the archive refused requests; stopped (see the warnings above)"
    log "done: $(printf "%'d" "$(table_rows phenocam_images)") images; $(cat "$STATE_DIR"/short.d/*.tsv 2>/dev/null | wc -l) site-day(s) short of the archive's count"
}
