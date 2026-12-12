# Inside Airbnb: collected Airbnb listings, nightly calendars and reviews for ~120 cities, regions
# and countries, quarterly since 2015.
#
# http://insideairbnb.com - CC BY 4.0; see inside_airbnb/LICENSE-inside_airbnb.txt.
#
# Files live at https://data.insideairbnb.com/<area>/<YYYY-MM-DD>/data/<file>.csv.gz, where
# <area> is one to three slugs (`ireland`, `united-states/ny/albany`). There is no index: the
# bucket refuses ListObjects, and a key that does not exist answers 403, not 404.
#
# Where the snapshot list comes from:
#
#   - The live site. get-the-data is a Gatsby page; its catalogue is a static-query JSON
#     (/page-data/sq/d/<hash>.json) holding every area's current snapshot plus the "archived"
#     toggle - about twelve months of quarterly snapshots. 614 snapshots of 124 areas on
#     2026-11-27. The hash changes with each site build, so it is looked up, not hard-coded.
#   - Old copies of the site. Snapshots drop off the page after a year but stay on the server
#     (amsterdam/2023-12-12 still downloads; it has been unlisted since 2024). Until 2022 the
#     page listed every archived snapshot inline, and the Internet Archive has kept it monthly
#     since 2015, so inside_airbnb/wayback_snapshots.tsv is the union of every snapshot those
#     copies name. inside_airbnb/harvest-wayback.sh regenerates it; it is committed so a load
#     does not depend on web.archive.org being up.
#
# A snapshot only an old page knows about may be gone from the server; that 403 is recorded as
# `missing` in the ledger and not asked again. A snapshot the live site lists must download - a
# refusal there is a block or a bug, and the load stops (see IAB_BLOCK below).
#
# Three tables per snapshot, each file one unit of work:
#
#   listings  detailed listings, 75-106 columns depending on the year. Read with every column
#             as a String under its own header name; the promoted columns are extracted from
#             a JSON rendering of the row, so a column a year did not have becomes an explicit
#             NULL rather than CSVWithNames' silent default (see clickhouse-loader-traps).
#   calendar  365 nights per listing, by name too; price columns are optional by design.
#   reviews   cumulative per snapshot, so a ReplacingMergeTree on (listing_id, id).
#
# Every row's area and snapshot_date come from the URL path, never from the file.

IAB_SITE="${IAB_SITE:-https://insideairbnb.com}"
IAB_DATA="${IAB_DATA:-https://data.insideairbnb.com}"
IAB_JOBS="${IAB_JOBS:-3}"
IAB_FILES="${IAB_FILES:-listings calendar reviews}"
IAB_UA="${IAB_UA:-ClickHouse datasets loader (https://github.com/ClickHouse/datasets)}"
# Consecutive failed downloads of site-listed files before every worker stands down.
IAB_BLOCK_AFTER="${IAB_BLOCK_AFTER:-10}"

iab_block_marker() { echo "$STATE_DIR/blocked"; }
iab_fail_counter() { echo "$STATE_DIR/consecutive-failures"; }

# iab_site_catalogue - TSV: area, snapshot_date, country_name, region_name, city_name, scrape_id.
# Dies rather than printing nothing: an empty catalogue would read as "everything is loaded".
iab_site_catalogue() {
    local pd hash f
    pd="$(curl -fsS --max-time 120 --retry 3 -A "$IAB_UA" "$IAB_SITE/page-data/get-the-data/page-data.json")" \
        || die "could not fetch the get-the-data page data"
    f="$WORK_DIR/catalogue.json"
    for hash in $(python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin).get("staticQueryHashes", [])))' <<<"$pd"); do
        curl -fsS --max-time 300 --retry 3 -A "$IAB_UA" -o "$f" "$IAB_SITE/page-data/sq/d/$hash.json" || continue
        grep -q '"allData"' "$f" && break
        rm -f "$f"
    done
    [ -s "$f" ] || die "no static query of get-the-data holds the dataset catalogue; the site has changed"
    python3 - "$f" "$IAB_DATA" <<'PY'
import json, sys
ds = json.load(open(sys.argv[1]))["data"]["allData"]["datasets"]
base = sys.argv[2].rstrip("/") + "/"
out = set()
for x in ds:
    root = x["dataRoot"].replace("http://", "https://")
    if not root.startswith(base):
        sys.exit("unexpected dataRoot " + root)
    area = root[len(base):].strip("/")
    if not area or any(c.isspace() or c in "'\"\\" for c in area):
        sys.exit("unusable area " + repr(area))
    out.add((area, x["publishDate"], x.get("country") or "", x.get("region") or "",
             x.get("city") or "", x.get("scrapeID") or ""))
if len(out) < 100:
    sys.exit("the catalogue lists only %d snapshots" % len(out))
for r in sorted(out):
    print("\t".join(r))
PY
}

# iab_refresh_snapshots - writes the site catalogue and the committed Wayback list into
# inside_airbnb_snapshots. Wayback first, site second, so a snapshot both know keeps the site's
# names (ReplacingMergeTree on seen_at, and the site rows are a second later).
iab_refresh_snapshots() {
    local site="$WORK_DIR/site.tsv" n now
    iab_site_catalogue > "$site" || die "could not read the site catalogue"
    n="$(wc -l < "$site")"
    log "the live site lists $n snapshots"
    now="$(date -u '+%F %T')"
    awk -F'\t' -v now="$now" 'NF >= 2 && $1 !~ /^#/ {print $1 "\t" $2 "\twayback\t\t\t\t\t" now}' \
        "$DATASET_DIR/wayback_snapshots.tsv" \
        | ch --query "INSERT INTO \`$DB\`.inside_airbnb_snapshots FORMAT TSV"
    sleep 1
    now="$(date -u '+%F %T')"
    awk -F'\t' -v now="$now" '{print $1 "\t" $2 "\tsite\t" $3 "\t" $4 "\t" $5 "\t" $6 "\t" now}' "$site" \
        | ch --query "INSERT INTO \`$DB\`.inside_airbnb_snapshots FORMAT TSV"
}

# iab_pending - "area date file source" for every unit with no ledger row. Areas are slugs with
# no whitespace (iab_site_catalogue refuses any other), so xargs -L1 can split on spaces.
iab_pending() {
    local files
    files="$(for f in $IAB_FILES; do printf "'%s'," "$f"; done)"
    ch_query "
        SELECT s.area, toString(s.snapshot_date), f, s.source
        FROM (SELECT area, snapshot_date, source FROM \`$DB\`.inside_airbnb_snapshots FINAL
              WHERE snapshot_date >= toDate('${IAB_FROM:-1970-01-01}')
                AND area LIKE '${IAB_AREA:-%}') AS s
        ARRAY JOIN [${files%,}] AS f
        LEFT ANTI JOIN (SELECT area, snapshot_date, file FROM \`$DB\`.inside_airbnb_files FINAL) AS l
            ON l.area = s.area AND l.snapshot_date = s.snapshot_date AND l.file = f
        ORDER BY s.snapshot_date DESC, s.area, f
        FORMAT TSV" | tr '\t' ' '
}

iab_qid() { printf 'iab-%s-%s' "$3" "$(printf '%s/%s' "$1" "$2" | md5sum | cut -c1-16)"; }

# iab_url <area> <date> <file> - percent-encodes the path; some area slugs are not ASCII
# (argentina/ciudad-autónoma-de-buenos-aires/...).
iab_url() {
    python3 -c 'import sys, urllib.parse; print(sys.argv[1] + "/" + urllib.parse.quote(sys.argv[2]))' \
        "$IAB_DATA" "$1/$2/data/$3.csv.gz"
}

# The columns each file must have, or the unit stops the load: a missing key column is a format
# change, and loading on would fill the table with defaults.
iab_required() {
    case "$1" in
        listings) echo "id" ;;
        calendar) echo "listing_id date available" ;;
        reviews)  echo "listing_id id date reviewer_id" ;;
    esac
}

iab_path_columns() {
    local area="$1" date="$2" c r t
    IFS=/ read -r c r t <<<"$area"
    printf "'%s' AS area, '%s' AS country, '%s' AS region, '%s' AS city, toDate('%s') AS snapshot_date" \
        "$area" "$c" "${r:-}" "${t:-}" "$date"
}

# The SELECTs. Every one reads the file by header name; listings through a JSON rendering of the
# whole row so the column set may vary freely.
iab_listings_select() {
    local f="$1" path="$2"
    cat <<SQL
WITH formatRowNoNewline('JSONEachRow', *) AS record,
     (n -> JSONExtractString(record, n)) AS s,
     (n -> nullIf(s(n), '')) AS sn
SELECT
    $path,
    toUInt64(s('id')) AS id,
    toUInt64OrZero(s('scrape_id')) AS scrape_id,
    toDateOrNull(s('last_scraped')) AS last_scraped,
    s('name') AS name,
    toUInt64OrZero(s('host_id')) AS host_id,
    s('host_name') AS host_name,
    toDateOrNull(s('host_since')) AS host_since,
    multiIf(s('host_is_superhost') = 't', true, s('host_is_superhost') = 'f', false, NULL) AS host_is_superhost,
    toUInt32OrNull(splitByChar('.', s('host_listings_count'))[1]) AS host_listings_count,
    toUInt32OrNull(s('calculated_host_listings_count')) AS calculated_host_listings_count,
    s('neighbourhood_cleansed') AS neighbourhood_cleansed,
    s('neighbourhood_group_cleansed') AS neighbourhood_group_cleansed,
    toFloat64OrNull(s('latitude')) AS latitude,
    toFloat64OrNull(s('longitude')) AS longitude,
    s('property_type') AS property_type,
    s('room_type') AS room_type,
    toUInt16OrNull(s('accommodates')) AS accommodates,
    toFloat32OrNull(s('bathrooms')) AS bathrooms,
    s('bathrooms_text') AS bathrooms_text,
    toFloat32OrNull(s('bedrooms')) AS bedrooms,
    toFloat32OrNull(s('beds')) AS beds,
    toDecimal64OrNull(replaceRegexpAll(s('price'), '[\$,]', ''), 2) AS price,
    toUInt32OrNull(s('minimum_nights')) AS minimum_nights,
    toUInt32OrNull(s('maximum_nights')) AS maximum_nights,
    toUInt16OrNull(s('availability_30')) AS availability_30,
    toUInt16OrNull(s('availability_365')) AS availability_365,
    toUInt32OrNull(s('number_of_reviews')) AS number_of_reviews,
    toDateOrNull(s('first_review')) AS first_review,
    toDateOrNull(s('last_review')) AS last_review,
    toFloat32OrNull(s('review_scores_rating')) AS review_scores_rating,
    toFloat32OrNull(s('reviews_per_month')) AS reviews_per_month,
    multiIf(s('instant_bookable') = 't', true, s('instant_bookable') = 'f', false, NULL) AS instant_bookable,
    s('license') AS license,
    record
FROM file('$f', CSVWithNames)
SQL
}

IAB_CALENDAR_STRUCTURE="listing_id String, date String, available String, price String, adjusted_price String, minimum_nights String, maximum_nights String"
IAB_REVIEWS_STRUCTURE="listing_id String, id String, date String, reviewer_id String, reviewer_name String, comments String"

iab_calendar_select() {
    local f="$1" path="$2"
    cat <<SQL
SELECT
    $path,
    toUInt64(listing_id) AS listing_id,
    toDate(date) AS date,
    available = 't' AS available,
    toDecimal64OrNull(replaceRegexpAll(price, '[\$,]', ''), 2) AS price,
    toDecimal64OrNull(replaceRegexpAll(adjusted_price, '[\$,]', ''), 2) AS adjusted_price,
    toUInt32OrNull(minimum_nights) AS minimum_nights,
    toUInt32OrNull(maximum_nights) AS maximum_nights
FROM file('$f', CSVWithNames, '$IAB_CALENDAR_STRUCTURE')
SQL
}

iab_reviews_select() {
    local f="$1" path="$2"
    cat <<SQL
SELECT
    toUInt64(listing_id) AS listing_id,
    toUInt64(id) AS id,
    toDate(date) AS date,
    toUInt64OrZero(reviewer_id) AS reviewer_id,
    reviewer_name,
    comments,
    $path
FROM file('$f', CSVWithNames, '$IAB_REVIEWS_STRUCTURE')
SQL
}

# iab_check_select <file kind> <file> - one row: the file's row count, then the number of rows
# whose key columns do not parse. Run before the insert; a non-zero second number stops the unit.
iab_check_select() {
    local kind="$1" f="$2"
    case "$kind" in
        listings) echo "SELECT count(), countIf(toUInt64OrNull(JSONExtractString(formatRowNoNewline('JSONEachRow', *), 'id')) IS NULL) FROM file('$f', CSVWithNames)" ;;
        calendar) echo "SELECT count(), countIf(toUInt64OrNull(listing_id) IS NULL OR toDateOrNull(date) IS NULL OR available NOT IN ('t', 'f')) FROM file('$f', CSVWithNames, '$IAB_CALENDAR_STRUCTURE')" ;;
        reviews)  echo "SELECT count(), countIf(toUInt64OrNull(listing_id) IS NULL OR toUInt64OrNull(id) IS NULL OR toDateOrNull(date) IS NULL) FROM file('$f', CSVWithNames, '$IAB_REVIEWS_STRUCTURE')" ;;
    esac
}

# Settings for reading listings: every inferred column a plain String, so nothing is guessed from
# a sample (clickhouse-loader-traps: schema inference commits on a sample).
IAB_LOCAL_ARGS=(--input_format_csv_use_best_effort_in_schema_inference 0
                --schema_inference_make_columns_nullable 0
                --input_format_csv_empty_as_default 1
                --input_format_allow_errors_num 0)

# iab_ledger <area> <date> <file> <url> <status> <bytes> <rows> <header as a JSON array> <qid>
# As JSONEachRow, built by json.dumps: the header is a list of arbitrary strings, and a TSV array
# literal needs exactly one round of escaping that is easy to get wrong (clickhouse-loader-traps).
iab_ledger() {
    python3 -c '
import json, sys, datetime
a = sys.argv[1:]
print(json.dumps({"area": a[0], "snapshot_date": a[1], "file": a[2], "url": a[3], "status": a[4],
    "bytes": int(a[5]), "rows": int(a[6]), "header": json.loads(a[7]), "query_id": a[8],
    "loaded_at": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S")}))
' "$@" | ch --query "INSERT INTO \`$DB\`.inside_airbnb_files FORMAT JSONEachRow"
}

# iab_load_unit <area> <date> <file> <source>
#   exit 0  loaded, or recorded as missing
#   exit 1  a download failed (counts towards the block threshold; the unit stays pending)
#   exit 255 a format change or a count mismatch - stops xargs, because every later unit would
#            fail the same way and nothing watches an empty ledger
iab_load_unit() {
    local area="$1" date="$2" kind="$3" source="$4"
    local table="inside_airbnb_$kind" url qid dir f code attempt=0 header cols rows src bad c
    [ ! -e "$(iab_block_marker)" ] || return 1
    url="$(iab_url "$area" "$date" "$kind")"
    qid="$(iab_qid "$area" "$date" "$kind")"
    dir="$WORK_DIR/units/$qid"; f="$dir/$kind.csv.gz"
    rm -rf "$dir"; mkdir -p "$dir"
    while :; do
        code="$(curl -sS --max-time 3600 -A "$IAB_UA" -o "$f" -w '%{http_code}' "$url" 2>/dev/null || echo 000)"
        case "$code" in
            200) break ;;
            403|404)
                if [ "$source" = wayback ]; then
                    iab_ledger "$area" "$date" "$kind" "$url" missing 0 0 '[]' "$qid"
                    log "$area $date $kind: gone from the server (HTTP $code); recorded as missing"
                    rm -rf "$dir"; return 0
                fi ;;
        esac
        attempt=$((attempt + 1))
        if [ "$attempt" -ge 4 ]; then
            warn "$area $date $kind: HTTP $code after $attempt attempts"
            c=$(( $(cat "$(iab_fail_counter)" 2>/dev/null || echo 0) + 1 ))
            echo "$c" > "$(iab_fail_counter)"
            if [ "$c" -ge "$IAB_BLOCK_AFTER" ]; then
                warn "$c consecutive downloads failed; standing every worker down"
                touch "$(iab_block_marker)"
            fi
            rm -rf "$dir"; return 1
        fi
        sleep $((attempt * 20))
    done
    echo 0 > "$(iab_fail_counter)"
    gzip -t "$f" 2>/dev/null || { warn "$area $date $kind: corrupt gzip"; rm -rf "$dir"; return 1; }

    # The header, read with Python's csv module rather than `zcat | head -1`, which is SIGPIPE
    # under pipefail (clickhouse-loader-traps). The first character says whether any data row
    # follows: a header-only listings file (china/beijing/beijing 2024-12-27) gives the listings
    # check's schema inference nothing to read, it fails with CANNOT_EXTRACT_TABLE_STRUCTURE, and
    # that stopped the whole backfill on 2026-11-28. Such a file is recorded as empty below.
    header="$(python3 -c '
import csv, gzip, json, sys
with gzip.open(sys.argv[1], "rt", encoding="utf-8-sig", errors="replace", newline="") as fh:
    r = csv.reader(fh)
    h = next(r, [])
    print(("1" if next(r, None) is not None else "0") + json.dumps(h))' "$f")" || { warn "$area $date $kind: unreadable header"; rm -rf "$dir"; exit 255; }
    has_rows="${header:0:1}"; header="${header:1}"
    for c in $(iab_required "$kind"); do
        grep -q "\"$c\"" <<<"$header" || { warn "$area $date $kind: no column '$c' in $header"; rm -rf "$dir"; exit 255; }
    done

    if [ "$has_rows" = 0 ]; then
        iab_ledger "$area" "$date" "$kind" "$url" empty "$(stat -c %s "$f")" 0 "$header" "$qid"
        log "$area $date $kind: the file has a header and no rows; recorded as empty"
        rm -rf "$dir"; return 0
    fi

    # The 2015-era calendar (four columns) writes the price unquoted, so $1,250.00 splits into
    # two fields and the row has five: new-york-city 2015-01-01 stopped the backfill at row
    # 678,902 on 2026-11-29. Files whose prices all stayed under $1,000 never showed it. The price
    # is the last column, so everything after the third field is joined back into it.
    if [ "$kind" = calendar ] && [ "$header" = '["listing_id", "date", "available", "price"]' ]; then
        python3 -c '
import csv, gzip, sys
src, dst = sys.argv[1], sys.argv[2]
fixed = 0
with gzip.open(src, "rt", encoding="utf-8-sig", errors="replace", newline="") as i, \
     gzip.open(dst, "wt", encoding="utf-8", newline="", compresslevel=1) as o:
    w = csv.writer(o, lineterminator="\n")
    for n, row in enumerate(csv.reader(i)):
        if len(row) > 4:
            row = row[:3] + [",".join(row[3:])]
            fixed += 1
        elif len(row) < 4 and n > 0:
            sys.exit("row %d has %d fields" % (n, len(row)))
        w.writerow(row)
print(fixed)' "$f" "$f.fixed" > "$dir/fixed" \
            || { warn "$area $date $kind: could not rejoin unquoted prices"; rm -rf "$dir"; exit 255; }
        mv "$f.fixed" "$f"
        [ "$(cat "$dir/fixed")" = 0 ] || log "$area $date $kind: rejoined $(cat "$dir/fixed") unquoted prices of \$1,000 or more"
    fi

    read -r src bad < <(ch_local "${IAB_LOCAL_ARGS[@]}" --query "$(iab_check_select "$kind" "$f")" --output-format TSV) \
        || { warn "$area $date $kind: could not read the file"; rm -rf "$dir"; exit 255; }
    [ "${bad:-1}" = 0 ] || { warn "$area $date $kind: $bad of $src rows have unparseable key columns"; rm -rf "$dir"; exit 255; }
    # Inside Airbnb does publish header-only files (switzerland/vd/vaud/2025-06-06/calendar is 77
    # bytes unpacked). An empty INSERT is an error (Code 108), which would leave the unit pending
    # for ever, so it is recorded as what it is.
    if [ "$src" = 0 ]; then
        iab_ledger "$area" "$date" "$kind" "$url" empty "$(stat -c %s "$f")" 0 "$header" "$qid"
        log "$area $date $kind: the file has a header and no rows; recorded as empty"
        rm -rf "$dir"; return 0
    fi

    # Whatever an earlier attempt at this unit committed is removed first, by name.
    drop_parts_of "$table" "$qid"
    local path sel
    path="$(iab_path_columns "$area" "$date")"
    case "$kind" in
        listings) sel="$(iab_listings_select "$f" "$path")" ;;
        calendar) sel="$(iab_calendar_select "$f" "$path")" ;;
        reviews)  sel="$(iab_reviews_select "$f" "$path")" ;;
    esac
    local -a CH_INSERT_ARGS=(--max_insert_threads 1)
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$sel" "${IAB_LOCAL_ARGS[@]}"; then
        drop_parts_of "$table" "$qid"
        warn "$area $date $kind: insert failed"; rm -rf "$dir"; return 1
    fi
    rows="$(inserted_rows "$qid")"
    if [ "$rows" != "$src" ]; then
        drop_parts_of "$table" "$qid"
        warn "$area $date $kind: inserted $rows rows of $src"; rm -rf "$dir"; exit 255
    fi
    iab_ledger "$area" "$date" "$kind" "$url" loaded "$(stat -c %s "$f")" "$rows" "$header" "$qid"
    log "$area $date $kind: $(printf "%'d" "$rows") rows"
    rm -rf "$dir"
}

# iab_run - the whole job, for populate and update alike: refresh the snapshot list, then load
# every unit without a ledger row.
iab_run() {
    rm -f "$(iab_block_marker)"; echo 0 > "$(iab_fail_counter)"
    iab_refresh_snapshots
    local units="$WORK_DIR/units.txt" n
    iab_pending > "$units"
    n="$(wc -l < "$units")"
    [ "$n" -gt 0 ] || { log "every known snapshot is loaded"; return 0; }
    log "$n file(s) to load, $IAB_JOBS at a time"
    local rc=0
    DATASETS_NO_LOCK=1 xargs -P "$IAB_JOBS" -L1 "$SCRIPT_PATH" --unit < "$units" || rc=$?
    [ ! -e "$(iab_block_marker)" ] || die "data.insideairbnb.com stopped answering; the remaining units are still pending"
    # 123: some unit returned 1-125 (a download), 124: one returned 255 and xargs stopped.
    [ "$rc" != 124 ] || die "a unit hit a format change or a row-count mismatch; see the log"
    local left; left="$(iab_pending | wc -l)"
    [ "$left" = 0 ] || warn "$left file(s) still pending after this run"
}
