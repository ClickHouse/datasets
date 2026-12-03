# OpenAQ: the measurements come from the open archive on AWS (anonymous S3, one gzipped CSV per
# location per local day, 25.7 million of them); the location and license metadata from API v3,
# which needs a free key in OPENAQ_API_KEY (config.env).
#
# One cycle - openaq_sync - serves both populate and update:
#   1. metadata: every location and license from the API, and which locations may be loaded;
#   2. listing:  every file in the archive with its Last-Modified, without downloading any
#                (format One lists and never GETs - 0.5 s for a location of 3,447 files);
#   3. plan:     listed files of loadable locations whose (path, Last-Modified) is not in the
#                openaq_files ledger - new files and the ones OpenAQ patched since;
#   4. load:     those files in batches, OPENAQ_JOBS at a time, ledgered after each batch lands.

OPENAQ_BUCKET="openaq-data-archive"
OPENAQ_BUCKET_URL="https://$OPENAQ_BUCKET.s3.amazonaws.com"
OPENAQ_API="https://api.openaq.org/v3"
# Read as plain CSV, by position, every field a String converted explicitly below. CSVWithNames
# with a structure matches by name and fills a missing column with defaults in silence; by
# position, a reordered file trips one of the strict conversions or the location check instead.
#
# Two layouts, and a glob mixes them. Nearly every file is the nine columns
#   location_id,sensors_id,location,datetime,lat,lon,parameter,units,value
# but some from early 2016 carry eleven, with lat and lon each followed by an empty duplicate:
#   location_id,sensors_id,location,datetime,lat,lat,lon,lon,parameter,units,value
#   404,707,Soddy Daisy-404,2016-03-06T14:00:00-05:00,35.14,,-85.1697,,o3,ppm,0.039
# A nine-column read of one of those fails with "There is no line feed. "�" found instead" - the
# first byte of µg/m³ - which stopped the first populate after nine batches. So twelve columns
# are read, a short row padded with empties, and a row is the wide layout when its tenth is set.
OPENAQ_CSV_STRUCT='c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String, c9 String, c10 String, c11 String, c12 String'
: "${OPENAQ_JOBS:=8}"
: "${OPENAQ_BATCH_FILES:=40000}"
# Each glob is its own s3() read with up to max_threads streams, so a batch's thread demand is
# globs x max_threads. 200 globs at max_threads = 32 asked for thousands of threads per query, and
# eight such queries hit the server's 10,000-thread cap (CANNOT_SCHEDULE_TASK) on 2026-11-23.
: "${OPENAQ_BATCH_GLOBS:=50}"
# Batches that may fail before the run stops starting new ones. The source is a public S3 bucket
# that does not rate-limit; a failure here is far more likely a file the parser rejects - which
# repeats - than weather, and a run that carries on turns a bug into a silently partial table.
: "${OPENAQ_MAX_FAILURES:=3}"

################################################################################
# 1. Metadata from the API
################################################################################

# openaq_api_get <path?query> <output file>
# The free tier allows 60 requests a minute and 2,000 an hour; a whole metadata refresh is ~60.
openaq_api_get() {
    local path="$1" out="$2" code attempt
    for attempt in 1 2 3 4 5 6 7 8; do
        code="$(curl -sS -o "$out" -w '%{http_code}' --max-time 300 \
                     -H "X-API-Key: $OPENAQ_API_KEY" -H 'Accept: application/json' "$OPENAQ_API/$path")" || code=000
        case "$code" in
            200) return 0 ;;
            401|403) die "the OpenAQ API refused the key in OPENAQ_API_KEY (HTTP $code)" ;;
            429) warn "API rate limit on $path; waiting a minute"; sleep 65 ;;
            *) warn "HTTP $code from $OPENAQ_API/$path (attempt $attempt)"; sleep $((attempt * 10)) ;;
        esac
    done
    die "could not fetch $OPENAQ_API/$path"
}

# openaq_load_metadata: reloads openaq_licenses and openaq_locations whole.
openaq_load_metadata() {
    [ -n "${OPENAQ_API_KEY:-}" ] || die "OPENAQ_API_KEY is not set in config.env. The license of every
     location comes from the API, and nothing is loaded without it: some providers' terms forbid
     commercial use. A key is free at https://explore.openaq.org/register."
    local api="$WORK_DIR/api" page=1 n total=0 s
    rm -rf "$api"; mkdir -p "$api"
    openaq_api_get "licenses?limit=1000" "$api/licenses.json"
    while :; do
        openaq_api_get "locations?limit=1000&page=$page" "$api/locations-$(printf %05d "$page").json"
        n="$(ch_local --query "SELECT length(JSONExtractArrayRaw(json, 'results')) FROM file('$api/locations-$(printf %05d "$page").json', 'JSONAsString')")"
        total=$((total + n))
        [ "$n" -ge 1000 ] || break
        page=$((page + 1))
        sleep 1.1
    done
    # Today's API knows about 60-odd thousand locations; a few thousand means the paging broke
    # or the API answered with something else, and loading the gate from it would exclude most
    # of the archive.
    [ "$total" -ge 20000 ] || die "the API listed only $total locations; refusing to rebuild the license gate from that"
    log "API: $total locations"

    s="$(create_staging openaq_licenses)"
    ch_insert_local "$s" "
        SELECT JSONExtract(r, 'id', 'UInt32') AS id, JSONExtractString(r, 'name') AS name,
               JSONExtractBool(r, 'commercialUseAllowed') AS commercial_use_allowed,
               JSONExtractBool(r, 'attributionRequired') AS attribution_required,
               JSONExtractBool(r, 'shareAlikeRequired') AS share_alike_required,
               JSONExtractBool(r, 'modificationAllowed') AS modification_allowed,
               JSONExtractBool(r, 'redistributionAllowed') AS redistribution_allowed,
               JSONExtractString(r, 'sourceUrl') AS source_url
        FROM file('$api/licenses.json', 'JSONAsString')
        ARRAY JOIN JSONExtractArrayRaw(json, 'results') AS r"
    [ "$(table_rows "$s")" -gt 0 ] || die "the API returned no licenses"
    replace_from_staging openaq_licenses "$s"

    # A location is left out when a license recorded for it forbids commercial use or
    # redistribution: this collection is published for anyone, for any purpose, and OpenAQ's
    # terms make provider terms binding on users. On 2026-11-23 that was one license of twelve -
    # the ACT Government's, four Canberra stations. A license id the API does not describe is
    # left out too, since nobody can say what it permits.
    #
    # A location with no license recorded is loaded, and so is one the API does not know at all.
    # That was a decision, taken 2026-11-23 with the numbers in front of it: they are 23% of the
    # archive's files - every Chinese, Korean and Indian (CPCB) station among them - and OpenAQ
    # publishes them openly on AWS Open Data under terms in which publishers grant it the right
    # to redistribute. Leaving them out would have removed whole countries over an empty field.
    s="$(create_staging openaq_locations)"
    ch_insert_local "$s" "
        WITH lic AS (
            SELECT JSONExtract(r, 'id', 'UInt32') AS id,
                   multiIf(NOT JSONExtractBool(r, 'commercialUseAllowed'), 'does not allow commercial use',
                           NOT JSONExtractBool(r, 'redistributionAllowed'), 'does not allow redistribution', '') AS why
            FROM file('$api/licenses.json', 'JSONAsString')
            ARRAY JOIN JSONExtractArrayRaw(json, 'results') AS r),
        (SELECT mapFromArrays(groupArray(id), groupArray(why)) FROM lic) AS why_by_id
        SELECT *,
               multiIf(NOT arrayAll(i -> mapContains(why_by_id, i), license_ids), 'a licence the API does not describe',
                       arrayStringConcat(arrayFilter(x -> x != '',
                           arrayMap((i, n) -> if(why_by_id[i] = '', '', concat(n, ' ', why_by_id[i])), license_ids, license_names)), '; ')
               ) AS excluded_because,
               excluded_because = '' AS included
        FROM (
            SELECT JSONExtract(r, 'id', 'UInt32') AS id,
                   JSONExtractString(r, 'name') AS name,
                   JSONExtractString(r, 'locality') AS locality,
                   JSONExtractString(r, 'timezone') AS timezone,
                   JSONExtractString(r, 'country', 'code') AS country_code,
                   JSONExtractString(r, 'country', 'name') AS country,
                   JSONExtractString(r, 'owner', 'name') AS owner,
                   JSONExtractString(r, 'provider', 'name') AS provider,
                   JSONExtract(r, 'provider', 'id', 'UInt32') AS provider_id,
                   JSONExtractBool(r, 'isMonitor') AS is_monitor,
                   JSONExtractBool(r, 'isMobile') AS is_mobile,
                   arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(r, 'instruments')) AS instruments,
                   JSONExtract(r, 'coordinates', 'latitude', 'Nullable(Float64)') AS lat,
                   JSONExtract(r, 'coordinates', 'longitude', 'Nullable(Float64)') AS lon,
                   arrayMap(x -> JSONExtract(x, 'id', 'UInt32'), JSONExtractArrayRaw(r, 'sensors')) AS sensor_ids,
                   arrayMap(x -> JSONExtractString(x, 'parameter', 'name'), JSONExtractArrayRaw(r, 'sensors')) AS sensor_parameters,
                   arrayMap(x -> JSONExtractString(x, 'parameter', 'units'), JSONExtractArrayRaw(r, 'sensors')) AS sensor_units,
                   arrayMap(x -> JSONExtract(x, 'id', 'UInt32'), JSONExtractArrayRaw(r, 'licenses')) AS license_ids,
                   arrayMap(x -> JSONExtractString(x, 'name'), JSONExtractArrayRaw(r, 'licenses')) AS license_names,
                   parseDateTimeBestEffortOrNull(JSONExtractString(r, 'datetimeFirst', 'utc'), 'UTC') AS datetime_first,
                   parseDateTimeBestEffortOrNull(JSONExtractString(r, 'datetimeLast', 'utc'), 'UTC') AS datetime_last
            FROM file('$api/locations-*.json', 'JSONAsString')
            ARRAY JOIN JSONExtractArrayRaw(json, 'results') AS r)
        ORDER BY id"
    log "locations: $(ch_query "SELECT countIf(included) || ' included, ' || countIf(NOT included) || ' excluded' FROM \`$DB\`.\`$s\`")"
    replace_from_staging openaq_locations "$s"
}

################################################################################
# 2. Listing
################################################################################

# openaq_list_archive <output.tsv>: location_id, path, file_time, size of every file in the archive.
# ~25,700 LIST pages and not a single GET. A LIST is paged and every page waits for the token of
# the one before, so one query over the whole prefix takes 34 minutes; nine, one per
# leading digit of the location id, each list their own prefix at the same time: 11 minutes. A glob naming
# the locations - locationid={1,2,...} - does not help: ClickHouse does not expand the braces into
# prefixes, and lists the whole archive to match them.
openaq_list_archive() {
    local out="$1" n floor d pids=() failed=0
    for d in 1 2 3 4 5 6 7 8 9; do
        ch_local --query "
            SELECT toUInt32(extract(_path, 'locationid=(\\d+)/')) AS location_id,
                   substring(_path, length('$OPENAQ_BUCKET/') + 1) AS path, _time AS file_time, _size AS size
            FROM s3('$OPENAQ_BUCKET_URL/records/csv.gz/locationid=$d*/year=*/month=*/*.csv.gz', NOSIGN, 'One')
            FORMAT TSV" > "$out.$d" &
        pids+=($!)
    done
    for d in "${pids[@]}"; do wait "$d" || failed=1; done
    [ "$failed" = 0 ] || die "listing the archive failed"
    cat "$out".[1-9] > "$out"; rm -f "$out".[1-9]
    n="$(wc -l < "$out")"
    # An empty or truncated listing is a complete load as far as the plan can tell. The archive
    # held 25.7 million files in November 2026 and only grows; the ledger is a floor too.
    floor="$(ch_query "SELECT uniqExact(path) FROM \`$DB\`.openaq_files")"
    [ "$n" -ge 20000000 ] && [ "$n" -ge "${floor:-0}" ] \
        || die "the archive listing has $n files, fewer than expected (ledger holds ${floor:-0}); refusing to plan from it"
    log "archive: $(printf "%'d" "$n") files"
}

################################################################################
# 3. Plan
################################################################################

# openaq_plan <listing.tsv> <batches dir>
# Writes one directory per batch: `globs` (one S3 glob per line) and `files.tsv` (the ledger rows
# to write once the batch has landed).
openaq_plan() {
    local listing="$1" dir="$2" pending="$WORK_DIR/pending.tsv"
    # The join is on the writer, in a temporary table of the session: the ledger is the size of
    # the listing, and only what is pending comes back. A location whose every listed file is
    # pending is loaded through one glob over its whole prefix, a month the same way; otherwise
    # the files are named. Naming more than was listed costs nothing: anything a glob picks up
    # that the listing did not see is loaded and left unrecorded, and simply loaded again later.
    ch --multiquery --query "
        CREATE TEMPORARY TABLE listing (location_id UInt32, path String, file_time DateTime, size UInt32);
        INSERT INTO listing FROM INFILE '$listing' FORMAT TSV;
        SELECT 'listed', uniqExact(location_id), count() FROM listing
        UNION ALL SELECT 'loadable', uniqExact(location_id), count() FROM listing
            WHERE location_id NOT IN (SELECT id FROM \`$DB\`.openaq_locations WHERE NOT included)
        UNION ALL SELECT 'unknown to the API', uniqExact(location_id), count() FROM listing
            WHERE location_id NOT IN (SELECT id FROM \`$DB\`.openaq_locations)
        INTO OUTFILE '$WORK_DIR/plan-summary.tsv' TRUNCATE FORMAT TSV;
        SELECT location_id, path, file_time, size,
               count() OVER (PARTITION BY location_id) = lt AS whole_location,
               count() OVER (PARTITION BY location_id, month) = mt AS whole_month
        FROM (
            SELECT *, replaceRegexpOne(path, '/[^/]*$', '') AS month,
                   count() OVER (PARTITION BY location_id) AS lt,
                   count() OVER (PARTITION BY location_id, month) AS mt
            FROM listing
            WHERE location_id NOT IN (SELECT id FROM \`$DB\`.openaq_locations WHERE NOT included))
        WHERE (path, file_time) NOT IN (SELECT path, file_time FROM \`$DB\`.openaq_files)
        ORDER BY location_id, path
        INTO OUTFILE '$pending' TRUNCATE FORMAT TSV" || die "planning failed"
    while IFS=$'\t' read -r what locs files; do log "$what: $(printf "%'d" "$locs") locations, $(printf "%'d" "$files") files"; done < "$WORK_DIR/plan-summary.tsv"
    # What the monitor compares the ledger against: the source's own count, not ours.
    state_set loadable_files "$(awk -F'\t' '$1 == "loadable" {print $3}' "$WORK_DIR/plan-summary.tsv")"

    rm -rf "$dir"; mkdir -p "$dir"
    awk -F'\t' -v OFS='\t' -v dir="$dir" -v maxf="$OPENAQ_BATCH_FILES" -v maxg="$OPENAQ_BATCH_GLOBS" '
        function flush_group(   glob, i, s) {
            if (gkey == "") return
            if (gkind == "loc") glob = "records/csv.gz/locationid=" gloc "/*/*/*.csv.gz"
            else if (gkind == "month") glob = gmonth "/*.csv.gz"
            else if (gn == 1) glob = gmonth "/" gnames[1] ".csv.gz"
            else { s = gnames[1]; for (i = 2; i <= gn; i++) s = s "," gnames[i]; glob = gmonth "/{" s "}.csv.gz" }
            if (bfiles > 0 && (bfiles + gn > maxf || bglobs + 1 > maxg)) close_batch()
            if (bfiles == 0) { batch++; bdir = sprintf("%s/%06d", dir, batch); system("mkdir -p " bdir) }
            print glob > (bdir "/globs")
            for (i = 1; i <= gn; i++) print grows[i] > (bdir "/files.tsv")
            bfiles += gn; bglobs++
            gkey = ""; gn = 0
        }
        function close_batch() { close(bdir "/globs"); close(bdir "/files.tsv"); bfiles = 0; bglobs = 0 }
        {
            month = $2; sub(/\/[^\/]*$/, "", month)
            name = $2; sub(/^.*\//, "", name); sub(/\.csv\.gz$/, "", name)
            if ($5 == 1)      { kind = "loc";   key = "loc:" $1 }
            else if ($6 == 1) { kind = "month"; key = "month:" month }
            else              { kind = "files"; key = "files:" month }
            if (key != gkey) { flush_group(); gkey = key; gkind = kind; gloc = $1; gmonth = month }
            gn++; gnames[gn] = name; grows[gn] = $1 OFS $2 OFS $3 OFS $4
        }
        END { flush_group(); if (bfiles > 0) close_batch() }' "$pending"
}

################################################################################
# 4. Load
################################################################################

# openaq_load_batch <batch dir>: one INSERT reading every glob of the batch, then the ledger.
openaq_load_batch() {
    local b="$1" name union="" g n rows qid
    name="$(basename "$b")"
    [ ! -e "$WORK_DIR/stop" ] || return 0
    while IFS= read -r g; do
        [ -z "$union" ] || union+=" UNION ALL "
        union+="SELECT *, _path, _time FROM s3('$OPENAQ_BUCKET_URL/$g', NOSIGN, 'CSV', '$OPENAQ_CSV_STRUCT')"
    done < "$b/globs"
    n="$(wc -l < "$b/files.tsv")"
    qid="openaq-$name-$(date -u +%s)-$$"
    # Strict on purpose: toUInt32 and toFloat64 throw on anything that is not a number, and the
    # datetime must be the one format the archive uses. A file that breaks any of these fails
    # its batch loudly rather than landing as zeros. parseDateTimeBestEffort is safe here only because the regex has already
    # pinned the year: it returns the epoch for anything before 1970 without complaint.
    if ! ch --max_query_size 67108864 --query_id "$qid" --query "
        INSERT INTO \`$DB\`.openaq_measurements
            (parameter, location_id, sensor_id, datetime, utc_offset, value, units, location, lat, lon, file_time)
        SELECT parameter,
               -- The row's location, not the path's. Some 2021 files of the Polish GIOS network
               -- hold a neighbour's readings: location-60180-20210109.csv.gz carries 71 rows of
               -- 60181 (its own sensor 386083 and its own name), and 60181 has no file for that
               -- day and no copy of those readings anywhere else. The row describes itself
               -- consistently; the path is the export's mistake. Dropping such rows would lose
               -- them outright, and rejecting the file stopped the populate at batch 419.
               toUInt32(location_id) + throwIf(layout_unknown, 'a row in neither the nine- nor the eleven-column layout') AS location_id,
               toUInt32(sensors_id),
               -- OrNull and one check covering both, because the order in which ClickHouse
               -- evaluates the two halves of a sum is not defined: with the plain parser, a bad
               -- value died inside it with a message about digits, before the check could name it.
               ifNull(parseDateTimeBestEffortOrNull(datetime, 'UTC'), toDateTime(0, 'UTC'))
                   + throwIf(parseDateTimeBestEffortOrNull(datetime, 'UTC') IS NULL
                             OR NOT match(datetime, '^(19[7-9]\\d|2\\d{3})-\\d\\d-\\d\\dT\\d\\d:\\d\\d:\\d\\d([+-]\\d\\d:\\d\\d|Z)\$'),
                             'unexpected datetime format'),
               if(endsWith(datetime, 'Z'), 0,
                  if(substring(datetime, 20, 1) = '-', -1, 1) * (toInt16(substring(datetime, 21, 2)) * 60 + toInt16(substring(datetime, 24, 2)))),
               toFloat64(value), units, location, toFloat64(lat), toFloat64(lon), _time
        FROM (
            SELECT c1 AS location_id, c2 AS sensors_id, c3 AS location,
                   -- Newfoundland's offsets were written with a sign on the minutes as well -
                   -- 2016-04-13T00:30:00-02:-30 for UTC-2:30 - and the parser refuses them.
                   -- Only a negative hour is mended; any other oddity still fails the format check.
                   replaceRegexpOne(c4, '^(.*[-]\\d\\d):-(\\d\\d)\$', '\\\\1:\\\\2') AS datetime, c5 AS lat,
                   if(wide, c7, c6) AS lon, if(wide, c9, c7) AS parameter, if(wide, c10, c8) AS units,
                   if(wide, c11, c9) AS value, _path, _time,
                   c12 != '' OR (wide AND (c6 != '' OR c8 != '')) AS layout_unknown
            FROM (SELECT *, c10 != '' AS wide FROM ($union))
            -- A row that gives no position at all - both coordinates empty - is skipped: lat and
            -- lon are not Nullable, and NaN is refused by the materialized map coordinates. Seen
            -- in three rows of a test location (397216, 2022-12-04). A coordinate that is present
            -- but not a number still fails the batch.
            WHERE NOT (c5 = '' AND if(wide, c7, c6) = ''))
        SETTINGS input_format_csv_skip_first_lines = 1, input_format_csv_allow_variable_number_of_columns = 1, max_threads = 4, max_insert_threads = 4,
                 min_insert_block_size_rows = 8000000, min_insert_block_size_bytes = 1073741824" </dev/null; then
        mkdir -p "$WORK_DIR/failed"; touch "$WORK_DIR/failed/$name"
        if [ "$(ls "$WORK_DIR/failed" | wc -l)" -ge "$OPENAQ_MAX_FAILURES" ]; then
            touch "$WORK_DIR/stop"
            warn "batch $name failed; $OPENAQ_MAX_FAILURES batches have now failed, so no more will start"
        else
            warn "batch $name failed; its files stay pending"
        fi
        return 1
    fi
    rows="$(inserted_rows "$qid")"
    # Every file has a header and at least one row; a batch of files that wrote nothing is a read
    # that went wrong, not a batch of empty files.
    [ "${rows:-0}" -gt 0 ] || { warn "batch $name wrote no rows from $n files; not recording it"; return 1; }
    ch --query "INSERT INTO \`$DB\`.openaq_files (location_id, path, file_time, size) FORMAT TSV" < "$b/files.tsv" \
        || { warn "batch $name loaded but its ledger rows did not land; it will be loaded again"; return 1; }
    rm -rf "$b"
    log "batch $name: $(printf "%'d" "$n") files, $(printf "%'d" "$rows") rows"
}

# openaq_sync <script path>: the whole cycle. The script is re-entered with --batch for each batch.
openaq_sync() {
    local script="$1" listing="$WORK_DIR/listing.tsv" batches="$WORK_DIR/batches" total failed=0
    # OPENAQ_RESUME=1 loads the batches an interrupted run left planned, skipping the twelve
    # minutes of metadata and listing. Safe because a batch's files stay pending until it is
    # recorded; a file patched in between is loaded in its newer form under its older
    # Last-Modified, and the next full run simply loads it again.
    if [ "${OPENAQ_RESUME:-0}" = 1 ] && [ -n "$(ls -A "$batches" 2>/dev/null)" ]; then
        log "resuming the batches already planned in $batches"
    else
        openaq_load_metadata
        openaq_list_archive "$listing"
        openaq_plan "$listing" "$batches"
    fi
    rm -rf "$WORK_DIR/failed" "$WORK_DIR/stop"
    total="$(find "$batches" -mindepth 1 -maxdepth 1 -type d | wc -l)"
    if [ "$total" = 0 ]; then log "nothing to load"; return 0; fi
    log "$total batches to load, $OPENAQ_JOBS at a time"
    find "$batches" -mindepth 1 -maxdepth 1 -type d | sort \
        | DATASETS_NO_LOCK=1 xargs -P "$OPENAQ_JOBS" -L1 "$script" --batch || failed=1
    [ ! -e "$WORK_DIR/stop" ] || die "stopped after $OPENAQ_MAX_FAILURES failed batches; see the log above. What was
     recorded in openaq_files is complete, and a re-run carries on from there."
    [ "$failed" = 0 ] || die "$(ls "$WORK_DIR/failed" 2>/dev/null | wc -l) batch(es) failed; their files stay pending for the next run"
    log "done: $(ch_query "SELECT formatReadableQuantity(count()) FROM \`$DB\`.openaq_measurements") rows, $(ch_query "SELECT formatReadableQuantity(uniqExact(path)) FROM \`$DB\`.openaq_files") files"
}
