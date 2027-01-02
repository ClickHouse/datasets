# OONI. Three sources, all anonymous:
#
#   s3://ooni-data-eu-fra/clickhouse_export/csv/  OONI's own export of its fastpath table, one
#       zstd CSV per month (fastpath_YYYYMM.csv.zstd, 141 GB in all), and of its jsonl index
#       (jsonl_0..27.csv.zstd, ~90 GB). The export stopped on 2025-05-20: later months are
#       270-byte files holding only the header, re-exported empty every week since.
#   api.ooni.io/api/v1   the same fastpath table, live. /aggregation gives OONI's count per day
#       in one request; /measurements pages through a day 100,000 rows at a time.
#   github.com/citizenlab/test-lists   the URL lists, as a tarball.
#
# One cycle - ooni_sync - serves populate and update:
#   1. ooni_daily_counts from /aggregation, and the test lists;
#   2. every export file whose (name, size) is not in ooni_loads, OONI_EXPORT_JOBS at a time;
#   3. every day where ooni_fastpath holds clearly fewer rows than OONI counts - the days since the
#      export stopped, the days it ends short, and the recent days still collecting late uploads -
#      from the API, OONI_API_JOBS at a time.
# Step 3 only runs once step 2 has nothing left, because it plans from what the export holds.

OONI_BUCKET_URL="https://ooni-data-eu-fra.s3.eu-central-1.amazonaws.com"
OONI_EXPORT_URL="$OONI_BUCKET_URL/clickhouse_export/csv"
OONI_API="https://api.ooni.io/api/v1"
OONI_TEST_LISTS_URL="https://codeload.github.com/citizenlab/test-lists/tar.gz/refs/heads/master"

# The writer is shared with several other backfills; three months at a time is ~3 cores of zstd
# and CSV parsing.
: "${OONI_EXPORT_JOBS:=3}"
# OONI is a small non-profit and api.ooni.io is what OONI Explorer runs on. Two connections, each
# waiting for its page: ~15,000 rows a second, the 2025-06 onward gap in about a day.
: "${OONI_API_JOBS:=2}"
: "${OONI_API_PAGE:=100000}"
# A day is fetched again while it holds less than this share of OONI's count. Measured on April
# 2025, the export is 3 to 384 measurements a day short of the live table - uploads that arrived
# after it was exported - so 0.995 leaves the export's days alone and catches its partial ones.
: "${OONI_DAY_COMPLETE:=0.995}"
# Probes upload late, by days and occasionally weeks. Days younger than this are fetched again on
# every update while they are short by more than 0.1%; a day fetched when at least this old is
# final, so a day the API itself cannot page through in full is not fetched for ever.
: "${OONI_SETTLE_DAYS:=30}"
# Units that may fail before the run stops starting new ones. Neither source rate-limits in a way
# seen so far; a repeating failure is a format change, and carrying on would make it a partial table.
: "${OONI_MAX_FAILURES:=3}"

OONI_FASTPATH_HEADER='"measurement_uid","report_id","input","probe_cc","probe_asn","test_name","test_start_time","measurement_start_time","filename","scores","platform","anomaly","confirmed","msm_failure","domain","software_name","software_version","control_failure","blocking_general","is_ssl_expected","page_len","page_len_ratio","server_cc","server_asn","server_as_name","test_version","architecture","engine_name","engine_version","test_runtime","blocking_type","test_helper_address","test_helper_type","ooni_run_link_id"'
OONI_JSONL_HEADER='"report_id","input","s3path","linenum","measurement_uid","date","source"'

# Read by position, every field a String converted strictly below: CSVWithNames with a structure
# matches by name and fills a missing column with defaults in silence. The header is checked
# against the constants above before a file is loaded, so a reordered export stops the run.
ooni_csv_struct() {
    local n="$1" i out=""
    for i in $(seq 1 "$n"); do out="$out${out:+, }c$i Nullable(String)"; done
    echo "$out"
}

ooni_fail() {
    # ooni_fail <unit>: count a failed unit; at OONI_MAX_FAILURES, raise the stop marker that every
    # worker checks before starting.
    mkdir -p "$WORK_DIR/failed"; touch "$WORK_DIR/failed/$(echo "$1" | tr '/' '_')"
    [ "$(ls "$WORK_DIR/failed" | wc -l)" -lt "$OONI_MAX_FAILURES" ] || touch "$WORK_DIR/stop"
    return 1
}

################################################################################
# 1. Reference counts and test lists
################################################################################

ooni_load_daily_counts() {
    local dir="$WORK_DIR/aggregation" f s n from to end
    # Half a year at a time. The whole history in one request worked until 2026-12-30; since then
    # anything over about a year answers 400 {"detail":"Database query error"}.
    rm -rf "$dir"; mkdir -p "$dir"
    f="$dir/*.json"; from=2012-01-01; end="$(date_add "$(today_utc)" '1 DAY')"
    while [ "$from" \< "$end" ]; do
        to="$(date_add "$from" '6 MONTH')"; [ "$to" \< "$end" ] || to="$end"
        curl -sS --fail --retry 5 --retry-delay 30 --retry-all-errors --max-time 900 -o "$dir/$from.json" \
            "$OONI_API/aggregation?since=$from&until=$to&axis_x=measurement_start_day" \
            || die "could not fetch $OONI_API/aggregation for $from..$to"
        from="$to"
    done
    s="$(create_staging ooni_daily_counts)"
    ch_insert_local "$s" "
        SELECT toDate(substring(JSONExtractString(r, 'measurement_start_day'), 1, 10)) AS day,
               JSONExtract(r, 'measurement_count', 'UInt64') AS measurement_count,
               JSONExtract(r, 'anomaly_count', 'UInt64') AS anomaly_count,
               JSONExtract(r, 'confirmed_count', 'UInt64') AS confirmed_count,
               JSONExtract(r, 'failure_count', 'UInt64') AS failure_count,
               JSONExtract(r, 'ok_count', 'UInt64') AS ok_count,
               now() AS fetched_at
        FROM file('$f', 'JSONAsString')
        ARRAY JOIN JSONExtractArrayRaw(json, 'result') AS r"
    # 4,614 days and 3.79 billion measurements on 2026-11-27. Anything far below is a broken
    # answer, and planning from it would decide most of the history is complete.
    n="$(ch_query "SELECT count() >= 4500 AND sum(measurement_count) >= 3700000000 FROM \`$DB\`.\`$s\`")"
    [ "$n" = 1 ] || die "the aggregation API answered implausibly: $(ch_query "SELECT count(), sum(measurement_count) FROM \`$DB\`.\`$s\`")"
    replace_from_staging ooni_daily_counts "$s"
    log "OONI counts $(ch_query "SELECT formatReadableQuantity(sum(measurement_count)) FROM \`$DB\`.ooni_daily_counts") measurements"
}

ooni_load_test_lists() {
    local dir="$WORK_DIR/test-lists" s
    rm -rf "$dir"; mkdir -p "$dir"
    curl -sS --fail --retry 5 --retry-delay 30 --max-time 600 -o "$dir/lists.tgz" "$OONI_TEST_LISTS_URL" \
        || die "could not fetch the test lists"
    tar -xzf "$dir/lists.tgz" -C "$dir"
    s="$(create_staging ooni_test_lists)"
    # Every list file but the 00-LEGEND-* ones, read by position; the list name is the file name.
    ch_insert_local "$s" "
        SELECT replaceRegexpOne(_file, '\\\\.csv\$', '') AS list,
               c1 AS url, c2 AS category_code, c3 AS category_description,
               toDateOrNull(c4) AS date_added, c5 AS source, c6 AS notes
        FROM file('$dir/*/lists/*.csv', 'CSV', 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String')
        WHERE _file NOT LIKE '00-%' AND c1 != 'url'
        SETTINGS input_format_csv_allow_variable_number_of_columns = 1"
    # 39,896 lines across 148 lists on 2026-11-27.
    [ "$(ch_query "SELECT count() >= 30000 AND uniqExact(list) >= 100 FROM \`$DB\`.\`$s\`")" = 1 ] \
        || die "the test lists look truncated: $(ch_query "SELECT count(), uniqExact(list) FROM \`$DB\`.\`$s\`")"
    replace_from_staging ooni_test_lists "$s"
    log "test lists: $(table_rows ooni_test_lists) URLs"
}

################################################################################
# 2. The export
################################################################################

# ooni_list_export <output>: name<TAB>size of every export file, from a listing alone (format One
# lists and never GETs).
ooni_list_export() {
    ch_query "SELECT _file, _size FROM s3('$OONI_EXPORT_URL/*.csv.zstd', NOSIGN, One) ORDER BY _file FORMAT TSV" > "$1"
    # 162 fastpath months and 28 index shards on 2026-11-27. An empty or short listing must not
    # read as "nothing left to load".
    [ "$(grep -c '^fastpath_' "$1")" -ge 160 ] && [ "$(grep -c '^jsonl_' "$1")" -ge 28 ] \
        || die "the export listing is short: $(grep -c '^fastpath_' "$1") fastpath and $(grep -c '^jsonl_' "$1") jsonl files"
}

# ooni_export_pending <listing>: the files not yet loaded at their current size. A fastpath file
# under 1 KB is a month OONI exported empty; it is skipped and the API fills its days.
ooni_export_pending() {
    local loaded
    # Two columns, and TSV puts the tab between them. Building 'unit\tsize' as one value would come
    # out as a literal backslash-t, match nothing, and reload every file on every run.
    loaded="$(ch_query "SELECT unit, file_size FROM \`$DB\`.ooni_loads FINAL
                        WHERE kind IN ('fastpath_export', 'raw_index') FORMAT TSV")"
    awk -F'\t' '$2 >= 1024' "$1" | grep -vxF -f <(echo "$loaded"; echo '#none#') | cut -f1 || true
}

ooni_check_header() {
    local file="$1" want="$2" got
    got="$(ch_query "SELECT line FROM s3('$OONI_EXPORT_URL/$file', NOSIGN, LineAsString, 'line String', 'zstd') LIMIT 1")"
    [ "$got" = "$want" ] || { warn "$file: unexpected header: $got"; return 1; }
}

# ooni_load_export <file>: one export file, staged under its own name and moved in whole.
ooni_load_export() {
    local file="$1" size kind stage rows
    [ ! -e "$WORK_DIR/stop" ] || return 0
    size="$(awk -F'\t' -v f="$file" '$1 == f {print $2}' "$WORK_DIR/export-listing.tsv")"
    case "$file" in
        fastpath_*) kind=fastpath_export ;;
        jsonl_*)    kind=raw_index ;;
        *) warn "unknown export file $file"; ooni_fail "$file"; return 1 ;;
    esac
    log "$file: loading ($(numfmt --to=iec "$size"))"
    stage="ooni_stage_$(echo "${file%%.*}" | tr -c 'a-z0-9_\n' '_')"
    if [ "$kind" = fastpath_export ]; then
        ooni_check_header "$file" "$OONI_FASTPATH_HEADER" || { ooni_fail "$file"; return 1; }
        create_staging ooni_fastpath "$stage" >/dev/null
        # Strict conversions throughout: a value that does not parse fails the file, it does not
        # become a zero. ooni_run_link_id is \N in the export when absent, which reads as NULL.
        if ! ch_query "
            INSERT INTO \`$DB\`.\`$stage\`
            SELECT assumeNotNull(c1), assumeNotNull(c2), ifNull(c3, ''), assumeNotNull(c4),
                   toUInt32(assumeNotNull(c5)), assumeNotNull(c6),
                   toDateTime(assumeNotNull(c7), 'UTC'), toDateTime(assumeNotNull(c8), 'UTC'),
                   ifNull(c9, ''), ifNull(c10, ''), ifNull(c11, ''),
                   assumeNotNull(c12) = 't', assumeNotNull(c13) = 't', assumeNotNull(c14) = 't',
                   ifNull(c15, ''), ifNull(c16, ''), ifNull(c17, ''), ifNull(c18, ''),
                   toFloat32(assumeNotNull(c19)), toInt8(assumeNotNull(c20)), toInt32(assumeNotNull(c21)),
                   toFloat32(assumeNotNull(c22)), ifNull(c23, ''), toUInt32(assumeNotNull(c24)), ifNull(c25, ''),
                   ifNull(c26, ''), ifNull(c27, ''), ifNull(c28, ''), ifNull(c29, ''),
                   toFloat32(assumeNotNull(c30)), ifNull(c31, ''), ifNull(c32, ''), ifNull(c33, ''),
                   toUInt64OrNull(c34), 'export'
            FROM s3('$OONI_EXPORT_URL/$file', NOSIGN, 'CSV', '$(ooni_csv_struct 34)', 'zstd')
            WHERE throwIf(c12 NOT IN ('t', 'f') OR c13 NOT IN ('t', 'f') OR c14 NOT IN ('t', 'f'),
                          'anomaly/confirmed/msm_failure is not t or f') = 0
            SETTINGS input_format_csv_skip_first_lines = 1, max_insert_threads = 4"; then
            warn "$file: insert failed"; ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; ooni_fail "$file"; return 1
        fi
    else
        ooni_check_header "$file" "$OONI_JSONL_HEADER" || { ooni_fail "$file"; return 1; }
        create_staging ooni_raw_index "$stage" >/dev/null
        if ! ch_query "
            INSERT INTO \`$DB\`.\`$stage\`
            SELECT assumeNotNull(c5), ifNull(c1, ''), ifNull(c2, ''), assumeNotNull(c3),
                   toUInt32(assumeNotNull(c4)),
                   if(c6 IS NULL OR c6 IN ('', '1970-01-01'), NULL, toDate(c6)), ifNull(c7, '')
            FROM s3('$OONI_EXPORT_URL/$file', NOSIGN, 'CSV', '$(ooni_csv_struct 7)', 'zstd')
            SETTINGS input_format_csv_skip_first_lines = 1, max_insert_threads = 4"; then
            warn "$file: insert failed"; ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; ooni_fail "$file"; return 1
        fi
    fi
    rows="$(table_rows "$stage")"
    if [ "${rows:-0}" -eq 0 ]; then
        warn "$file: $size bytes and no rows"; ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; ooni_fail "$file"; return 1
    fi
    # The rows the file held per day, for the planner - read from the staging table while it is
    # still small, before the move.
    if [ "$kind" = fastpath_export ]; then
        ch_query "
            INSERT INTO \`$DB\`.ooni_loads (unit, kind, day, file_size, rows)
            SELECT '$file/' || toString(d), 'export_day', d, $size, count()
            FROM (SELECT toDate(measurement_start_time) AS d FROM \`$DB\`.\`$stage\`) GROUP BY d"
    fi
    append_from_staging "$(if [ "$kind" = fastpath_export ]; then echo ooni_fastpath; else echo ooni_raw_index; fi)" "$stage"
    ch_query "INSERT INTO \`$DB\`.ooni_loads (unit, kind, file_size, rows) VALUES ('$file', '$kind', $size, $rows)"
    log "$file: $rows rows"
}

################################################################################
# 3. Days from the API
################################################################################

# ooni_plan_api_days: day<TAB>expected for every day to fetch. A day's holding is the largest of
# what an API load left there (both sources, counted after the load), the rows the API returned
# for it (which can exceed the measurements where OONI's table holds duplicates - see
# ooni_load_api_day) and what the export files held for it - never a scan of ooni_fastpath itself.
ooni_plan_api_days() {
    ch_query "
        WITH api AS (SELECT day, max(day_rows) AS api_rows, max(source_rows) AS api_returned, max(loaded_at) AS last
                     FROM \`$DB\`.ooni_loads FINAL WHERE kind = 'api_day' GROUP BY day),
             exp AS (SELECT day, sum(rows) AS export_rows
                     FROM \`$DB\`.ooni_loads FINAL WHERE kind = 'export_day' GROUP BY day)
        SELECT c.day, c.measurement_count
        FROM \`$DB\`.ooni_daily_counts AS c
        LEFT JOIN api ON api.day = c.day
        LEFT JOIN exp ON exp.day = c.day
        WHERE c.day < today() AND c.measurement_count > 0
          AND greatest(api.api_rows, api.api_returned, exp.export_rows) < c.measurement_count
              * if(c.day >= today() - $OONI_SETTLE_DAYS, 0.999, $OONI_DAY_COMPLETE)
          AND NOT (api.last > '1970-01-02' AND toDate(api.last) >= c.day + $OONI_SETTLE_DAYS)
        ORDER BY c.day
        FORMAT TSV"
}

# ooni_api_get <url> <output>: one page. Retries what looks transient; a run of refusals raises
# the stop marker so the other workers stop asking too.
ooni_api_get() {
    local url="$1" out="$2" code attempt
    for attempt in 1 2 3 4 5 6 7 8; do
        [ ! -e "$WORK_DIR/stop" ] || return 1
        code="$(curl -sS -o "$out" -w '%{http_code}' --max-time 900 -H 'Accept: application/json' "$url")" || code=000
        case "$code" in
            200) return 0 ;;
            429) warn "API rate limit; waiting two minutes"; sleep 120 ;;
            403) warn "HTTP 403 from the API - treating it as a block"; touch "$WORK_DIR/stop"; return 1 ;;
            *)   warn "HTTP $code from $url (attempt $attempt)"; sleep $((attempt * 30)) ;;
        esac
    done
    return 1
}

# ooni_load_api_day <day> <expected>
ooni_load_api_day() {
    local day="$1" expected="$2" next dir url page=0 n returned=0 stage got uniq before after
    [ ! -e "$WORK_DIR/stop" ] || return 0
    next="$(date_add "$day" '1 DAY')"
    dir="$WORK_DIR/api/$day"; rm -rf "$dir"; mkdir -p "$dir"
    url="$OONI_API/measurements?since=${day}T00:00:00&until=${next}T00:00:00&limit=$OONI_API_PAGE&order=asc&order_by=measurement_start_time"
    while [ -n "$url" ]; do
        page=$((page + 1))
        ooni_api_get "$url" "$dir/page-$(printf %05d "$page").json" || { warn "api/$day: page $page failed"; rm -rf "$dir"; ooni_fail "api/$day"; return 1; }
        read -r n url < <(python3 -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
r = d["results"]
print(len(r), (d["metadata"].get("next_url") or "") if r else "")' "$dir/page-$(printf %05d "$page").json")
        returned=$((returned + n))
        [ "$n" -gt 0 ] || rm -f "$dir/page-$(printf %05d "$page").json"
        # Cannot happen unless the cursor goes round in circles; a day is ~20 pages.
        [ "$page" -lt 1000 ] || { warn "api/$day: 1000 pages and no end"; rm -rf "$dir"; ooni_fail "api/$day"; return 1; }
    done
    stage="ooni_stage_api_$(echo "$day" | tr - _)"
    create_staging ooni_fastpath "$stage" >/dev/null
    if ls "$dir"/page-*.json >/dev/null 2>&1; then
        # The API's columns; the rest are what the table defaults them to. test_start_time is the
        # timestamp a report_id opens with (20251101T000100Z_...), which is how OONI makes it.
        if ! ch_insert_local "$stage" "
            SELECT JSONExtractString(r, 'measurement_uid') AS measurement_uid,
                   JSONExtractString(r, 'report_id') AS report_id,
                   JSONExtractString(r, 'input') AS input,
                   JSONExtractString(r, 'probe_cc') AS probe_cc,
                   toUInt32(replaceOne(JSONExtractString(r, 'probe_asn'), 'AS', '')) AS probe_asn,
                   JSONExtractString(r, 'test_name') AS test_name,
                   parseDateTimeOrNull(substring(report_id, 1, 16), '%Y%m%dT%H%i%SZ', 'UTC') AS rt,
                   ifNull(rt, toDateTime(0, 'UTC')) AS test_start_time,
                   parseDateTime64BestEffort(JSONExtractString(r, 'measurement_start_time'), 6, 'UTC') AS mst,
                   toDateTime(mst, 'UTC') AS measurement_start_time,
                   JSONExtractRaw(r, 'scores') AS scores,
                   JSONExtractBool(r, 'anomaly') AS anomaly,
                   JSONExtractBool(r, 'confirmed') AS confirmed,
                   JSONExtractBool(r, 'failure') AS msm_failure,
                   domain(input) AS domain,
                   toFloat32(JSONExtractFloat(r, 'scores', 'blocking_general')) AS blocking_general,
                   'api' AS source
            FROM file('$dir/page-*.json', 'JSONAsString')
            ARRAY JOIN JSONExtractArrayRaw(json, 'results') AS r"; then
            warn "api/$day: parse failed"; ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; ooni_fail "api/$day"; return 1
        fi
    fi
    # Rows as the API returned them, counted off the pages: the staging table cannot say, because
    # a ReplacingMergeTree collapses equal keys within each inserted block. The last page can hold
    # a few rows stamped 00:00:00 the next day; they are left out of the table, not out of this.
    got="$returned"
    uniq="$(ch_query "SELECT uniqExactIf(measurement_uid, toDate(measurement_start_time) = '$day') FROM \`$DB\`.\`$stage\`")"
    # The API pages through the same table /aggregation counts, so the rows it returns - not the
    # distinct measurements - are what to hold against that count. They differ where OONI's own
    # table holds a measurement more than once: on 2026-04-23, after an overnight outage, the
    # backlog was processed about three times over and 17:00-18:00 UTC listed 315,341 rows for
    # 109,898 measurements, so the day had 1,673,057 measurements for a count of 1,872,154. One row
    # per measurement is kept. Far short in rows is a cursor or a server going wrong mid-day.
    if [ "$got" -lt "$(( expected * 95 / 100 ))" ]; then
        warn "api/$day: the API returned $got rows of the $expected it counts"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"; rm -rf "$dir"; ooni_fail "api/$day"; return 1
    fi
    before="$(ch_query "SELECT count() FROM \`$DB\`.ooni_fastpath WHERE toDate(measurement_start_time) = '$day'")"
    # Only what is not already there: the export's rows for a day it ends part-way through, and
    # whatever an earlier fetch of the day already brought, stay as they are.
    ch_query "
        INSERT INTO \`$DB\`.ooni_fastpath
        SELECT * FROM \`$DB\`.\`$stage\`
        WHERE toDate(measurement_start_time) = '$day'
          AND measurement_uid NOT IN (SELECT measurement_uid FROM \`$DB\`.ooni_fastpath
                                      WHERE toDate(measurement_start_time) = '$day')
        LIMIT 1 BY measurement_uid"
    after="$(ch_query "SELECT count() FROM \`$DB\`.ooni_fastpath WHERE toDate(measurement_start_time) = '$day'")"
    ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$stage\`"
    rm -rf "$dir"
    ch_query "INSERT INTO \`$DB\`.ooni_loads (unit, kind, day, rows, source_rows, expected, day_rows)
              VALUES ('api/$day', 'api_day', '$day', $((after - before)), $got, $expected, $after)"
    log "api/$day: $((after - before)) new of $uniq returned ($((got - uniq)) duplicate rows), $after held, OONI counts $expected"
}

################################################################################
# The cycle
################################################################################

# ooni_sync <script path>: the script is re-entered with --export <file> / --api-day <day> <n>.
ooni_sync() {
    local script="$1" pending failed=0
    rm -rf "$WORK_DIR/failed" "$WORK_DIR/stop"
    ooni_load_daily_counts
    ooni_load_test_lists

    ooni_list_export "$WORK_DIR/export-listing.tsv"
    pending="$(ooni_export_pending "$WORK_DIR/export-listing.tsv")"
    if [ -n "$pending" ]; then
        log "$(wc -l <<<"$pending") export file(s) to load, $OONI_EXPORT_JOBS at a time"
        # Largest first, so the long ones are not left running alone at the end.
        sort -t$'\t' -k2,2nr "$WORK_DIR/export-listing.tsv" | cut -f1 | grep -xF -f <(echo "$pending") \
            | DATASETS_NO_LOCK=1 xargs -P "$OONI_EXPORT_JOBS" -L1 "$script" --export || failed=1
        [ ! -e "$WORK_DIR/stop" ] || die "stopped after $OONI_MAX_FAILURES failed export files; see above"
        [ "$failed" = 0 ] || die "$(ls "$WORK_DIR/failed" 2>/dev/null | wc -l) export file(s) failed; the API days are planned from the export, so not starting them"
    fi

    ooni_plan_api_days > "$WORK_DIR/api-days.tsv"
    if [ -s "$WORK_DIR/api-days.tsv" ]; then
        log "$(wc -l < "$WORK_DIR/api-days.tsv") day(s) to fetch from the API, $OONI_API_JOBS at a time"
        # Newest first: the current days are what an update exists for, and a long backfill should
        # not hold them back.
        sort -r "$WORK_DIR/api-days.tsv" | tr '\t' ' ' \
            | DATASETS_NO_LOCK=1 xargs -P "$OONI_API_JOBS" -L1 "$script" --api-day || failed=1
        [ ! -e "$WORK_DIR/stop" ] || die "stopped: the API refused or $OONI_MAX_FAILURES days failed; see above"
        [ "$failed" = 0 ] || die "$(ls "$WORK_DIR/failed" 2>/dev/null | wc -l) day(s) failed; they stay pending for the next run"
    fi
    log "done: $(ch_query "SELECT formatReadableQuantity(count()) FROM \`$DB\`.ooni_fastpath") measurements, $(ch_query "SELECT formatReadableQuantity(count()) FROM \`$DB\`.ooni_raw_index") indexed"
}
