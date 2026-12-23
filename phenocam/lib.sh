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

# phenocam_api_page <url> <output> - one heavy page of the API, alone, waiting out a 429.
#
# The dailycounts pages used to be fetched four at a time, outside the agreed rate, with curl
# retrying every 10 seconds. From 2026-12-19 the server answered that with 429 and every daily
# run died here, before loading an image. So: one page at a time, PHENOCAM_PAGE_PAUSE seconds
# apart, and after a refusal a wait of minutes, or of what Retry-After asks if that is longer.
# A 403 is a block, not a rate limit, and is never retried.
PHENOCAM_PAGE_PAUSE="${PHENOCAM_PAGE_PAUSE:-5}"
PHENOCAM_API_WAITS="${PHENOCAM_API_WAITS:-60 120 300 600 1200}"
phenocam_api_page() {
    local url="$1" out="$2" wait reply code after
    for wait in $PHENOCAM_API_WAITS last; do
        reply="$(phenocam_curl --retry 0 -o "$out" -w '%{http_code} %header{retry-after}' "$url")" && return 0
        read -r code after <<<"$reply" || true
        [ "$code" != 403 ] || { warn "$url: 403, the archive refuses us"; return 1; }
        [ "$wait" != last ] || return 1
        [[ "$after" =~ ^[0-9]{1,4}$ ]] && [ "$after" -gt "$wait" ] && wait="$after"
        warn "$url: HTTP ${code:-none}; trying again in $wait s"
        sleep "$wait"
    done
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
    # against a stated 2,641,369, the extra one a row seen twice across a page boundary. So the
    # rows are deduplicated by (site, date), and what has to hold is that no day went missing -
    # the distinct count reaching the stated one.
    local struct="results Array(Tuple(local_date String, site String, rgb_count UInt32,
                  rgb_meta_count UInt32, ir_count UInt32, ir_meta_count UInt32))"
    for ((o = 0; o < expected; o += 100000)); do
        [ "$o" = 0 ] || sleep "$PHENOCAM_PAGE_PAUSE"
        phenocam_api_page "$PHENOCAM_URL/api/dailycounts/?format=json&limit=100000&offset=$o" "$dir/dc_$o.json" \
            || die "dailycounts: the page at offset $o did not download"
    done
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

# phenocam_insert_files <unit> <site> <ir 0|1> <dir of .jpg/.meta> <fingerprint>
# One insert of a directory's images, checked against what the streamer counted; sets
# PHENOCAM_ROWS. The query id is deterministic, so a half-written attempt is removable by name.
phenocam_insert_files() {
    local unit="$1" site="$2" ir="$3" files="$4" qid="phenocam-$1-$5" offset err rows
    PHENOCAM_ROWS=""
    # Minutes, or empty for the sites the cameras API does not list - not 0, which any()
    # over no rows would give, and which would put those images on Greenwich time.
    offset="$(ch_query "SELECT if(count() = 0, '', toString(any(utc_offset) * 60)) FROM \`$DB\`.phenocam_cameras WHERE site = '$site'")"
    drop_parts_of phenocam_images "$qid"
    if ! err="$(python3 -I "$DATASET_DIR/images.py" "$site" "$ir" "$offset" "$files" 2>"$files.count" \
                | ch --query_id "$qid" --max_insert_threads 1 --max_insert_block_size 2500 \
                     --min_insert_block_size_rows 0 --min_insert_block_size_bytes 536870912 \
                     --max_memory_usage 20000000000 \
                     --query "INSERT INTO \`$DB\`.phenocam_images
                              (site, infrared, local_time, utc_offset, file, width, height, bytes, meta, image)
                              FORMAT RowBinary" 2>&1)"; then
        case "$err" in
            *NO_DATA_TO_INSERT*) ;;
            *) warn "$unit: the insert failed: $(head -c 400 <<<"$err")"
               drop_parts_of phenocam_images "$qid"; return 1 ;;
        esac
    fi
    grep '^skipped ' "$files.count" | sed "s|^|$unit: |" >&2 || true
    rows="$(tail -1 "$files.count" | sed -n 's/.*: \([0-9]*\) images.*/\1/p')"
    [ -n "$rows" ] || { warn "$unit: the streamer reported no count"; return 1; }
    if [ "$rows" -gt 0 ] && [ "$(inserted_rows "$qid")" != "$rows" ]; then
        warn "$unit: streamed $rows images and the server wrote $(inserted_rows "$qid"); undoing"
        drop_parts_of phenocam_images "$qid"; return 1
    fi
    PHENOCAM_ROWS="$rows"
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

        # 4. one insert
        phenocam_insert_files "$unit" "$site" "$ir" "$dir/files" "$(md5sum "$dir/wanted" | cut -c1-12)" \
            || { rm -rf "$dir"; return 1; }
        rows="$PHENOCAM_ROWS"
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
    phenocam_pending_days | phenocam_units | phenocam_not_for_daac > "$WORK_DIR/units.txt"
    local n; n="$(wc -l < "$WORK_DIR/units.txt")"
    log "$n camera-month(s) pending, $(awk '{n += split($4, a, ",")} END {print n + 0}' "$WORK_DIR/units.txt") day(s)"
    if [ "$n" -gt 0 ]; then
        DATASETS_NO_LOCK=1 xargs -P "$PHENOCAM_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit \
            < "$WORK_DIR/units.txt" || true
    fi
    [ ! -e "$WORK_DIR/blocked" ] || die "the archive refused requests; stopped (see the warnings above)"
    log "done: $(printf "%'d" "$(table_rows phenocam_images)") images; $(cat "$STATE_DIR"/short.d/*.tsv 2>/dev/null | wc -l) site-day(s) short of the archive's count"
}

################################################################################
# The 2000-2023 backlog from NASA, not from PhenoCam
################################################################################
#
# NASA's ORNL DAAC archives the PhenoCam imagery as "PhenoCam Dataset v3.0: Digital Camera
# Imagery" (doi:10.3334/ORNLDAAC/2364, NASA open data policy): 49,461 tar.gz bundles, one per
# site-month, 738 sites, 2000-02 to 2023-12, 31.3 TB. A bundle holds <site>/<YYYY>/<MM>/ with
# every RGB and infrared JPEG of the month and its .meta - checked on bartlettir 2022-07: 2,410
# images, the archive's count for that month exactly, and every one byte-identical to the copy
# PhenoCam served. So the bundles replace two requests per image to phenocam.nau.edu, whose rate
# is agreed and low (above), with one download per month from NASA's CloudFront.
#
# The same table-is-the-ledger rule holds: a bundle inserts only the files whose names are not
# already in the table, so it and the PhenoCam path can never duplicate each other. Two state
# files carry the split between them:
#   $STATE_DIR/daac_granules.tsv  every bundle NASA has, from CMR; refreshed by each daac run
#   $STATE_DIR/daac_done.tsv      the site-months whose bundle has been loaded
# A site-month in the first and not the second is NASA's to load, and the PhenoCam path leaves
# it alone; once the bundle is in, whatever the archive has beyond it (late uploads, and images
# PhenoCam added after the 2023 snapshot) is the PhenoCam path's again. daac_done is a skip
# list, not a ledger: losing it costs a re-download, never a duplicate.
#
# Downloads need an Earthdata login token, EARTHDATA_TOKEN (urs.earthdata.nasa.gov, "Generate
# Token"; it expires after 60 days, and an expired one shows up as 401 - the run stops).
PHENOCAM_DAAC_JOBS="${PHENOCAM_DAAC_JOBS:-3}"

# phenocam_not_for_daac < units  ->  the units the PhenoCam path should load
phenocam_not_for_daac() {
    awk 'FILENAME == ARGV[1] { nasa[$1 " " $2] = 1; next }
         FILENAME == ARGV[2] { done[$1 " " $2] = 1; next }
         !(($1 " " $3) in nasa) || (($1 " " $3) in done)' \
        <(cut -f1,2 "$STATE_DIR/daac_granules.tsv" 2>/dev/null | tr '\t' ' ') \
        <(cat "$STATE_DIR/daac_done.tsv" 2>/dev/null | tr '\t' ' ') -
}

# phenocam_daac_unit <site> <YYYY-MM> <bytes> <sha256> <url>
phenocam_daac_unit() {
    local site="$1" month="$2" size="$3" sha="$4" url="$5"
    local work="${PHENOCAM_RUN_DIR:-$WORK_DIR}" unit="${1}_${2}"
    local dir="$work/units/${1}_${2}" code got ir sub total=0 listed=0 wanted
    [ ! -e "$work/blocked" ] || return 1
    rm -rf "$dir"; mkdir -p "$dir/x" "$dir/0" "$dir/1"

    # 1. the bundle, checked against CMR's size and SHA-256 before anything is unpacked. The token
    # goes in a config on stdin, not on the command line where ps shows it; curl drops it at the
    # redirect to CloudFront, whose URL is signed.
    # A single 403 is not a refusal: on 2026-12-05 00:09 one bundle got a 919-byte 403 after 292
    # good ones, and the same URL with the same token worked minutes later - but the run had
    # taken it as a block and stopped. So 401/403/429 get one retry a minute later, and only a
    # second one stops the run.
    local attempt
    for attempt in 1 2; do
        code="$(printf 'header = "Authorization: Bearer %s"\n' "$EARTHDATA_TOKEN" \
                | timeout --kill-after=30 4h curl -sS --location --retry 5 --retry-delay 30 --retry-connrefused \
                      --max-time 10800 --user-agent "$PHENOCAM_UA" -K - -o "$dir/b.tar.gz" -w '%{http_code}' "$url" \
                2>"$dir/curl.err" || true)"
        case "$code" in 401|403|429) [ "$attempt" = 2 ] || { sleep 60; continue; } ;; esac
        break
    done
    got="$(stat -c %s "$dir/b.tar.gz" 2>/dev/null || echo 0)"
    if [ "$code" != 200 ] || [ "$got" != "$size" ]; then
        warn "$unit: HTTP $code, $got of $size bytes: $(head -c 300 "$dir/curl.err")"
        case "$code" in 401|403|429) touch "$work/blocked" ;; esac
        rm -rf "$dir"; return 1
    fi
    if [ "$(sha256sum "$dir/b.tar.gz" | cut -c1-64)" != "$sha" ]; then
        warn "$unit: SHA-256 differs from CMR's"; rm -rf "$dir"; return 1
    fi

    # 2. unpacked flat into 0/ (RGB) and 1/ (infrared). Only regular .jpg/.meta files: anything
    # else a tarball could carry - a link, a device, another file - is dropped before a byte of it
    # is read. (Not tar's --wildcards '*.jpg' '*.meta': a month from before settings files has no
    # .meta, and an unmatched pattern fails the extraction.)
    if ! tar -xzf "$dir/b.tar.gz" -C "$dir/x" --no-same-owner --no-same-permissions 2>"$dir/tar.err"; then
        warn "$unit: tar failed: $(head -c 300 "$dir/tar.err")"; rm -rf "$dir"; return 1
    fi
    rm -f "$dir/b.tar.gz"
    find "$dir/x" ! -type d \( ! -type f -o ! \( -name '*.jpg' -o -name '*.meta' \) \) -print -delete \
        | sed "s|^|$unit: not an image, dropped: |" >&2
    find "$dir/x" -type f -name "${site}_IR_*" -exec mv -t "$dir/1" {} +
    find "$dir/x" -type f -exec mv -t "$dir/0" {} +

    # 3. per camera, only the files the table does not already hold, by name
    for ir in 0 1; do
        sub="$dir/$ir"
        listed=$(( listed + $(find "$sub" -name '*.jpg' | wc -l) ))
        ch_query "SELECT file FROM \`$DB\`.phenocam_images
                  WHERE site = '$site' AND infrared = $ir
                    AND local_time >= toDateTime('$month-01') AND local_time < toDateTime('$month-01') + INTERVAL 1 MONTH" \
            | sed 's/\.jpg$//' | sort -u > "$dir/have$ir"
        (cd "$sub" && find . -type f -printf '%f\n') \
            | awk 'FILENAME == ARGV[1] { have[$0] = 1; next }   # not NR == FNR: "have" is often empty
                   { b = $0; sub(/\.(jpg|meta)$/, "", b); if (b in have) print }' "$dir/have$ir" - \
            | (cd "$sub" && xargs -r -d '\n' rm -f --)
        wanted="$(find "$sub" -name '*.jpg' | wc -l)"
        [ "$wanted" -gt 0 ] || continue
        phenocam_insert_files "${site}_${ir}_${month}" "$site" "$ir" "$sub" \
            "daac-$(find "$sub" -name '*.jpg' -printf '%f\n' | sort | md5sum | cut -c1-12)" \
            || { rm -rf "$dir"; return 1; }
        total=$(( total + PHENOCAM_ROWS ))
    done

    printf '%s\t%s\n' "$site" "$month" >> "$STATE_DIR/daac_done.tsv"
    log "$unit: $total images loaded from NASA ($listed in the bundle)"
    rm -rf "$dir"
}

# phenocam_daac_run - every bundle for a site-month the table is short of
phenocam_daac_run() {
    require_config EARTHDATA_TOKEN
    export PHENOCAM_RUN_DIR="$WORK_DIR"
    rm -f "$WORK_DIR/blocked"; rm -rf "$WORK_DIR/units"
    touch "$STATE_DIR/daac_done.tsv"
    python3 -I "$DATASET_DIR/daac_granules.py" > "$WORK_DIR/granules.tsv" 2>"$WORK_DIR/granules.err" \
        || die "CMR: the granule listing failed: $(tail -c 300 "$WORK_DIR/granules.err")"
    local n; n="$(wc -l < "$WORK_DIR/granules.tsv")"
    [ "$n" -ge 49000 ] || die "CMR listed $n bundles; the collection has 49,461"
    mv "$WORK_DIR/granules.tsv" "$STATE_DIR/daac_granules.tsv"

    # pending site-months, either camera, that NASA has and that are not done
    phenocam_pending_days | awk -F'\t' '{print $1 "\t" substr($3, 1, 7)}' | sort -u \
        | awk -F'\t' 'FILENAME == ARGV[1] { done[$1 FS $2] = 1; next }
                      FILENAME == ARGV[2] { if (!(($1 FS $2) in done)) g[$1 FS $2] = $3 " " $4 " " $5; next }
                      ($1 FS $2) in g { print $1, $2, g[$1 FS $2] }' \
            "$STATE_DIR/daac_done.tsv" "$STATE_DIR/daac_granules.tsv" - > "$WORK_DIR/units.txt"
    n="$(wc -l < "$WORK_DIR/units.txt")"
    log "$n bundle(s) to load, $(awk '{s += $3} END {printf "%.2f", s / 1e12}' "$WORK_DIR/units.txt") TB"
    if [ "$n" -gt 0 ]; then
        DATASETS_NO_LOCK=1 xargs -P "$PHENOCAM_DAAC_JOBS" -L1 "$DATASET_DIR/daac/run.sh" --unit \
            < "$WORK_DIR/units.txt" || true
    fi
    [ ! -e "$WORK_DIR/blocked" ] || die "NASA refused requests (an expired EARTHDATA_TOKEN?); stopped"
    n="$(awk 'FILENAME == ARGV[1] { done[$1 " " $2] = 1; next } !(($1 " " $2) in done)' \
             <(tr '\t' ' ' < "$STATE_DIR/daac_done.tsv") "$WORK_DIR/units.txt" | wc -l)"
    [ "$n" -eq 0 ] || die "$n bundle(s) failed; a rerun retries them"
    log "done: $(printf "%'d" "$(table_rows phenocam_images)") images"
}
