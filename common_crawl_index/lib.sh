# Common Crawl's columnar URL index (cc-index-table), every crawl since 2013, and the host- and
# domain-level ranks of its web graph.
#
# https://commoncrawl.org - Common Crawl Terms of Use (https://commoncrawl.org/terms-of-use).
#
# The index is one Parquet file set per crawl and subset, under
#     cc-index/table/cc-main/warc/crawl=<crawl>/subset={warc,robotstxt,crawldiagnostics}/part-*.parquet
# 300 files per subset (a few crawls have 294-299), 0.1-1 GB each, ~99,300 files over 127 crawls.
# The list of crawls comes from index.commoncrawl.org/collinfo.json and the files of one crawl from
# crawl-data/<crawl>/cc-index-table.paths.gz - there is no anonymous listing of the bucket.
#
# Unit of work: CCI_FILES_PER_UNIT files of one crawl and subset. Each file is downloaded whole
# with one connection, checked against its own Parquet footer, transformed by clickhouse-local and
# inserted into the unit's own staging table; the insert must have written exactly the footer's row
# count. The complete unit is then moved into common_crawl_index (append_from_staging) between two
# ledger writes - 'moving' before, 'loaded' after - so a crash anywhere is settled exactly by the
# next run (cci_settle). Why units of several files rather than one: moving a part between tables
# on this disk is a CopyObject per file of the part, ~100 objects for this table, under a lock
# that stops every merge on the writer while it runs; 99,000 one-file moves would hold that lock
# for weeks. Twenty files make a unit of ~100 M rows and ~5,000 moves in all.
#
# The source traps, each handled here:
#   - data.commoncrawl.org (CloudFront) throttles. It answers 503 "Slow Down" to single requests
#     under load, and on 2026-11-28 answered 403 "Request blocked" to everything for about four
#     minutes after 24 concurrent Parquet readers. A 503 is retried with a growing pause; a 403
#     raises the stop marker at once, because every further request extends the block. And files
#     are downloaded with curl, one connection each, never read with url(): the Parquet reader
#     issues many parallel range requests per file, which is what set the block off.
#   - s3://commoncrawl refuses anonymous requests, listing and GET alike (403 on an unsigned GET,
#     AccessDenied on --no-sign-request). With AWS credentials of any account in the environment
#     CCI_TRANSPORT=s3 downloads from S3 instead, which is several times faster from us-east-1.
#   - The schema grew. 2013-2018 files have 27 columns; content_charset and content_languages
#     arrive in 2018, url_host_name_reversed and fetch_redirect later, content_truncated and
#     warc_record_id later still. The files are read with an explicit structure and
#     input_format_parquet_allow_missing_columns, so a column a file does not have is NULL - the
#     truthful value, "not recorded" - and the README lists the crawl where each column starts.
#   - fetch_time is INT96 nanoseconds in the old files and INT64 milliseconds in the new; every
#     value measured is a whole second, and the table stores DateTime.
#   - warc_record_id is the 16 raw bytes of the record's UUID, not text.
#   - The pre-2015 files are gzip-compressed Parquet (*.gz.parquet), later ones zstd; the reader
#     does not care, but the names differ.
#   - crawl and subset are not columns in the files, only directories in the path; they are taken
#     from the path the loader asked for, never from hive partitioning (use_hive_partitioning = 0).

CCI_BASE="${CCI_BASE:-https://data.commoncrawl.org}"
CCI_S3="s3://commoncrawl"
CCI_COLLINFO="${CCI_COLLINFO:-https://index.commoncrawl.org/collinfo.json}"
CCI_STATS="${CCI_STATS:-https://raw.githubusercontent.com/commoncrawl/cc-crawl-statistics/master/plots/crawlsize/monthly.csv}"
CCI_GRAPHS="${CCI_GRAPHS:-https://commoncrawl.org/web-graphs}"
CCI_UA="${CCI_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
CCI_PREFIX="cc-index/table/cc-main/warc"

# Two downloads at a time, one connection each. Common Crawl throttles its CDN for everyone at
# once, and blocked this machine outright at 24 concurrent readers.
: "${CCI_JOBS:=2}"
: "${CCI_FILES_PER_UNIT:=20}"
# auto: S3 when AWS credentials are present, else HTTPS.
: "${CCI_TRANSPORT:=auto}"
# Smoke-test narrowing only; the default is everything.
#   CCI_CRAWLS=CC-MAIN-2026-47,CC-MAIN-2013-20   only these crawls
#   CCI_SUBSETS=warc                              only these subsets
#   CCI_MAX_UNITS=1                               stop after planning this many units
#   CCI_SKIP_RANKS=1 / CCI_SKIP_INDEX=1           leave one half out
#   CCI_RELEASES=cc-main-2026-sep-oct-nov         only these web graph releases
: "${CCI_SUBSETS:=warc,robotstxt,crawldiagnostics}"

################################################################################
# Fetching
################################################################################

# cci_transport -> s3 or https
cci_transport() {
    case "$CCI_TRANSPORT" in
        s3|https) echo "$CCI_TRANSPORT" ;;
        auto)
            if command -v aws >/dev/null 2>&1 && aws sts get-caller-identity >/dev/null 2>&1; then echo s3; else echo https; fi ;;
        *) die "CCI_TRANSPORT must be auto, s3 or https" ;;
    esac
}

# cci_prefer_instance_role - drop exported credentials when the instance profile can read S3.
# common.sh exports DATASETS_AWS_PROFILE's Identity Center credentials once, at startup; they last
# hours, and a run lasts days, so on 2026-12-04 every head-object after 14:59 failed with
#     Credentials were refreshed, but the refreshed credentials are still expired.
# The instance role (datasets-commoncrawl-read) is refreshed by the CLI itself, and it is all
# s3://commoncrawl needs. Called in this shell, before anything is forked, so workers inherit it.
cci_prefer_instance_role() {
    # The s3api calls (head-object, the ranged header read) retry inside the CLI; adaptive mode
    # also slows the client down when the bucket answers SlowDown, which the default (3 tries) does not.
    export AWS_RETRY_MODE="${AWS_RETRY_MODE:-adaptive}" AWS_MAX_ATTEMPTS="${AWS_MAX_ATTEMPTS:-10}"
    [ -n "${AWS_ACCESS_KEY_ID:-}" ] || return 0
    command -v aws >/dev/null 2>&1 || return 0
    if env -u AWS_ACCESS_KEY_ID -u AWS_SECRET_ACCESS_KEY -u AWS_SESSION_TOKEN -u AWS_CREDENTIAL_EXPIRATION -u AWS_PROFILE \
           aws sts get-caller-identity >/dev/null 2>&1; then
        unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_CREDENTIAL_EXPIRATION AWS_PROFILE
        log "S3: using the instance role rather than the exported (expiring) credentials"
    fi
}

# cci_get <key or absolute URL> <output file> [head | <byte range>]
# One file, one connection, whole - or only its headers (head: the response headers are written
# to <output file>), or one byte range (e.g. 0-65535; a 206 is success). Every request to
# data.commoncrawl.org goes through here, so all of them share one policy: a 503/429 is retried
# with a growing pause, a 403 raises the stop marker for every worker. Returns 0 on success, 2
# when the source refused us, 4 on a 404, 1 on anything else after the retries.
cci_get() {
    local src="$1" out="$2" mode="${3:-}" url code attempt rc ok=200 extra=()
    case "$src" in http*) url="$src" ;; *) url="$CCI_BASE/$src" ;; esac
    case "$mode" in
        "") ;;
        head) extra=(-I) ;;
        [0-9]*-[0-9]*) extra=(-r "$mode"); ok=206 ;;
        *) die "cci_get: unknown mode $mode" ;;
    esac
    rm -f "$out"
    if [ -z "$mode" ] && [ "${CCI_TRANSPORT_RESOLVED:-https}" = s3 ] && [ "${url#"$CCI_BASE"/}" != "$url" ]; then
        # A missing key is 4, as over HTTPS: CC-MAIN-2012 has no cc-index-table.paths.gz, and a 1
        # there stopped the whole index on 2026-12-04. The CLI only says so in its message:
        #     fatal error: An error occurred (404) when calling the HeadObject operation: Key ... does not exist
        # A SlowDown (the bucket's 503) is waited out like the CDN's: with three workers the bucket
        # answered it 104 times on 2026-12-08, and five tries 20-100 s apart lost whole units to it,
        # three in a row ending the run. Up to ten tries, attempt^2 x 30 s apart (about 3 h in all);
        # any other error keeps five.
        local slow=0 other=0
        for attempt in $(seq 1 15); do
            aws s3 cp --only-show-errors "$CCI_S3/${url#"$CCI_BASE"/}" "$out" 2> "$out.err" && { rm -f "$out.err"; return 0; }
            if grep -q 'An error occurred (404)' "$out.err"; then rm -f "$out" "$out.err"; return 4; fi
            cat "$out.err" >&2
            if grep -qE 'SLOW_DOWN|SlowDown|\(503\)' "$out.err"; then
                slow=$((slow + 1)); [ "$slow" -le 10 ] || break
                sleep $((slow * slow * 30))
            else
                other=$((other + 1)); [ "$other" -lt 5 ] || break
                sleep $((other * 20))
            fi
        done
        rm -f "$out" "$out.err"
        return 1
    fi
    for attempt in 1 2 3 4 5 6; do
        [ ! -e "${CCI_RUN_DIR:-$WORK_DIR}/blocked" ] || return 2
        # The exit code as well as the status: a body cut off mid-transfer is a 200 with curl
        # exiting 18 or 56, and must be retried, not handed on as a short file.
        rc=0
        if [ "$mode" = head ]; then
            code="$(curl -sS -A "$CCI_UA" --connect-timeout 30 --max-time 120 -I -o "$out" -w '%{http_code}' "$url" 2>/dev/null)" || rc=$?
        else
            code="$(curl -sS -A "$CCI_UA" --connect-timeout 30 --max-time 3600 ${extra[@]+"${extra[@]}"} -o "$out" -w '%{http_code}' "$url" 2>/dev/null)" || rc=$?
        fi
        [ "$rc" = 0 ] || [ "$code" != "$ok" ] || code="$ok-but-curl-exit-$rc"
        case "$code" in
            "$ok") return 0 ;;
            404) rm -f "$out"; return 4 ;;
            403)
                rm -f "$out"
                touch "${CCI_RUN_DIR:-$WORK_DIR}/blocked"
                warn "403 from $url: Common Crawl is blocking this machine; stopping every worker"
                return 2 ;;
            503|429) warn "HTTP $code (slow down) from $url, attempt $attempt"; sleep $((attempt * attempt * 30)) ;;
            *) warn "HTTP $code from $url, attempt $attempt"; sleep $((attempt * 20)) ;;
        esac
        rm -f "$out"
    done
    return 1
}

################################################################################
# Catalogue: crawls and their files
################################################################################

# cci_collinfo <out.tsv> -> crawl, name, from, to, cdx-api per crawl, newest first as published
cci_collinfo() {
    local out="$1" n
    curl -fsS -A "$CCI_UA" --retry 5 --max-time 120 "$CCI_COLLINFO" | python3 -I -c '
import json, sys
for x in json.load(sys.stdin):
    print("\t".join([x["id"], x["name"], x["from"].replace("T", " "), x["to"].replace("T", " "), x["cdx-api"]]))
' > "$out.tmp" || die "could not read $CCI_COLLINFO"
    n="$(wc -l < "$out.tmp")"
    # 130 crawls on 2026-11-28, and one more every month.
    [ "$n" -ge 125 ] || die "collinfo.json lists only $n crawls; refusing to plan from it"
    mv "$out.tmp" "$out"
}

# cci_paths <crawl> -> the crawl's Parquet keys, one per line, cached; validated.
# Returns 4 when the crawl has no columnar index (the 2008-2012 crawls, and a crawl so new that
# its index is not published yet).
cci_paths() {
    local crawl="$1" dir="$WORK_DIR/paths" f bad n rc=0
    f="$dir/$crawl.txt"
    mkdir -p "$dir"
    if [ ! -s "$f" ]; then
        cci_get "crawl-data/$crawl/cc-index-table.paths.gz" "$f.gz" || rc=$?
        [ "$rc" = 0 ] || { rm -f "$f.gz"; return "$rc"; }
        # The listing of CC-MAIN-2026-34 starts with the directory itself,
        # "cc-index/table/cc-main/warc/crawl=CC-MAIN-2026-34/" - a zero-byte folder marker in the
        # bucket that the paths file was generated from. That line, and only that one, goes.
        gzip -dc "$f.gz" | grep -vx "$CCI_PREFIX/crawl=$crawl/" > "$f.tmp" || die "$crawl: cc-index-table.paths.gz is not gzip"
        rm -f "$f.gz"
        # Every line a Parquet file of this crawl in one of the three subsets; anything else is a
        # parse failure or a layout change, and loading around it would leave a hole.
        bad="$(grep -cvE "^$CCI_PREFIX/crawl=$crawl/subset=(warc|robotstxt|crawldiagnostics)/[^/]+\.parquet\$" "$f.tmp" || true)"
        [ "$bad" = 0 ] || die "$crawl: $bad unexpected lines in cc-index-table.paths.gz"
        n="$(grep -c '/subset=warc/' "$f.tmp" || true)"
        # 300 per crawl, 294 at the least (CC-MAIN-2017-34).
        [ "$n" -ge 250 ] || die "$crawl: only $n warc files in cc-index-table.paths.gz"
        mv "$f.tmp" "$f"
    fi
    cat "$f"
}

# cci_listing <collinfo.tsv> <out.tsv> -> crawl, subset, key of every file to load
cci_listing() {
    local info="$1" out="$2" crawl rc newest
    newest="$(head -n1 "$info" | cut -f1)"
    : > "$out.tmp"
    while IFS=$'\t' read -r crawl _; do
        if [ -n "${CCI_CRAWLS:-}" ] && ! tr ',' '\n' <<<"$CCI_CRAWLS" | grep -qx "$crawl"; then continue; fi
        rc=0
        cci_paths "$crawl" > "$WORK_DIR/paths.one" || rc=$?
        case "$rc" in
            0) awk -F/ -v c="$crawl" -v OFS='\t' '{ s = $6; sub(/^subset=/, "", s); print c, s, $0 }' "$WORK_DIR/paths.one" >> "$out.tmp" ;;
            4)
                # The ARC-era crawls never had one; the newest may not have one yet.
                case "$crawl" in
                    CC-MAIN-2008-2009|CC-MAIN-2009-2010|CC-MAIN-2012) ;;
                    "$newest") log "$crawl: no columnar index published yet" ;;
                    *) die "$crawl: cc-index-table.paths.gz is missing" ;;
                esac ;;
            2) die "Common Crawl refused the listing; stopped" ;;
            *) die "$crawl: could not fetch cc-index-table.paths.gz" ;;
        esac
    done < "$info"
    rm -f "$WORK_DIR/paths.one"
    awk -F'\t' -v keep=",$CCI_SUBSETS," 'index(keep, "," $2 ",")' "$out.tmp" > "$out"
    rm -f "$out.tmp"
    [ -s "$out" ] || die "the listing is empty"
    if [ -z "${CCI_CRAWLS:-}" ]; then
        # 99,285 files in 127 crawls on 2026-11-28.
        [ "$(cut -f1 "$out" | sort -u | wc -l)" -ge 127 ] || die "fewer crawls with a columnar index than on 2026-11-28 (127)"
    fi
    log "listing: $(wc -l < "$out") files in $(cut -f1 "$out" | sort -u | wc -l) crawls"
}

# cci_load_crawls <collinfo.tsv> - rebuilds common_crawl_crawls
cci_load_crawls() {
    local info="$1" stats="$WORK_DIR/monthly.csv" counts="$WORK_DIR/counts.tsv" s
    curl -fsS -A "$CCI_UA" --retry 5 --max-time 120 -o "$stats" "$CCI_STATS" \
        || { warn "could not read the crawl statistics; pages and urls will be NULL"; echo 'crawl,digest estim.,page,url' > "$stats"; }
    [ "$(head -n1 "$stats")" = 'crawl,digest estim.,page,url' ] || die "the header of $CCI_STATS changed: $(head -n1 "$stats")"
    : > "$counts"
    for f in "$WORK_DIR"/paths/*.txt; do
        [ -e "$f" ] || continue
        awk -F/ -v c="$(basename "$f" .txt)" '{ s = $6; sub(/^subset=/, "", s); n[s]++ }
            END { printf "%s\t%d\t%d\t%d\n", c, n["warc"], n["robotstxt"], n["crawldiagnostics"] }' "$f" >> "$counts"
    done
    s="$(create_staging common_crawl_crawls)"
    ch_insert_local "$s" "
        SELECT i.c1 AS crawl, i.c2 AS name,
               parseDateTimeInJodaSyntax(i.c3, 'yyyy-MM-dd HH:mm:ss', 'UTC') AS fetch_from,
               parseDateTimeInJodaSyntax(i.c4, 'yyyy-MM-dd HH:mm:ss', 'UTC') AS fetch_to,
               i.c5 AS cdx_api,
               toUInt16(ifNull(n.w, 0)) AS warc_files, toUInt16(ifNull(n.r, 0)) AS robotstxt_files,
               toUInt16(ifNull(n.d, 0)) AS crawldiagnostics_files,
               toUInt64OrNull(st.c3) AS pages, toUInt64OrNull(st.c4) AS urls
        FROM file('$info', TSV, 'c1 String, c2 String, c3 String, c4 String, c5 String') AS i
        LEFT JOIN file('$counts', TSV, 'crawl String, w Nullable(UInt32), r Nullable(UInt32), d Nullable(UInt32)') AS n ON n.crawl = i.c1
        LEFT JOIN file('$stats', CSV, 'c1 String, c2 String, c3 String, c4 String') AS st ON st.c1 = i.c1
        SETTINGS input_format_csv_skip_first_lines = 1, join_use_nulls = 1"
    [ "$(table_rows "$s")" = "$(wc -l < "$info")" ] || die "common_crawl_crawls: staged a different number of crawls than collinfo.json lists"
    replace_from_staging common_crawl_crawls "$s"
}

################################################################################
# The index
################################################################################

# What the files are read as. Types are the ones the files declare; columns that only newer files
# have are Nullable so that an older file's missing column reads as NULL. fetch_time as
# DateTime64(3) covers both the INT96 and the millisecond encodings (no time zone in the type: the
# structure sits inside a quoted string, and the value is an instant either way). Not DateTime64(9):
# that ends in 2262, and the reader throws on the whole file for one INT96 date past it - the
# robotstxt files of CC-MAIN-2019-43 have a date in the year 4619 or 0019 in one row or two each,
# and stopped the load on 2026-12-28.
CCI_STRUCT='url_surtkey String, url String, url_host_name String, url_host_tld Nullable(String),
    url_host_registry_suffix Nullable(String), url_host_registered_domain Nullable(String),
    url_host_private_suffix Nullable(String), url_host_private_domain Nullable(String),
    url_protocol String, url_port Nullable(Int32), url_path String, url_query Nullable(String),
    fetch_time DateTime64(3), fetch_status Int16, fetch_redirect Nullable(String),
    content_digest Nullable(String), content_mime_type Nullable(String), content_mime_detected Nullable(String),
    content_charset Nullable(String), content_languages Nullable(String), content_truncated Nullable(String),
    warc_record_id Nullable(String), warc_filename String, warc_record_offset Int32, warc_record_length Int32'

# cci_select <local parquet file> <crawl> <subset> - the transform, for clickhouse-local
#
# Left out, because each is a function of a column that is kept (README, "What was left out"):
# url_host_2nd_last_part .. url_host_5th_last_part (splitByChar('.', url_host_name)[-2] ..),
# url_host_name_reversed, and warc_segment (the directory after /segments/ in warc_filename).
#
# Two values the columns cannot hold are stored as "not recorded" rather than refused: a fetch_time
# outside DateTime's 1970-2106 is 1970-01-01 00:00:00, and a negative fetch_status (one -1 in
# CC-MAIN-2021-17) is 0, the source's own value for "no valid status code".
cci_select() {
    cat <<SQL
SELECT
    ifNull(url_host_registered_domain, '') AS url_host_registered_domain,
    url_surtkey,
    toDateTime(if(toUnixTimestamp64Milli(fetch_time) BETWEEN 0 AND 4294967295000, intDiv(toUnixTimestamp64Milli(fetch_time), 1000), 0), 'UTC')
        + throwIf(toUnixTimestamp64Milli(fetch_time) % 1000 != 0, 'fetch_time with a fraction of a second') AS fetch_time,
    url, url_host_name, url_host_tld, url_host_registry_suffix, url_host_private_suffix, url_host_private_domain,
    url_protocol, url_port, url_path, url_query,
    toUInt16(greatest(fetch_status, 0)) AS fetch_status,
    fetch_redirect, content_digest, content_mime_type, content_mime_detected,
    content_charset, content_languages, content_truncated,
    warc_filename,
    toUInt32(warc_record_offset) + throwIf(warc_record_offset < 0, 'negative warc_record_offset') AS warc_record_offset,
    toUInt32(warc_record_length) + throwIf(warc_record_length <= 0, 'non-positive warc_record_length') AS warc_record_length,
    -- The 16 raw bytes of the record's UUID, in order: hex is the WARC-Record-ID's
    -- urn:uuid without the dashes (checked against a fetched record), and toUUID refuses any
    -- other length.
    if(warc_record_id IS NULL, NULL, toUUID(lower(hex(warc_record_id)))) AS warc_record_id,
    '$2' AS crawl,
    '$3' AS subset
FROM file('$1', Parquet, '$CCI_STRUCT')
SETTINGS input_format_parquet_allow_missing_columns = 1, use_hive_partitioning = 0
SQL
}

# cci_footer_rows <local parquet file> -> num_rows from the footer; fails if it is not Parquet
cci_footer_rows() {
    ch_local --query "SELECT num_rows FROM file('$1', ParquetMetadata)" 2>/dev/null
}

cci_stage_name() { echo "common_crawl_index_stage_$(printf '%s' "$1" | md5sum | cut -c1-16)"; }

# cci_load_unit <unit file: crawl TAB subset TAB key per line> - run by the workers
cci_load_unit() {
    local unit="$1" run="${CCI_RUN_DIR:?}" crawl subset key first s dl rows written qid rc staged expected=0 ok=1 fails bad_data=0
    local ledger
    [ ! -e "$run/blocked" ] && [ ! -e "$run/stop" ] || return 0
    first="$(head -n1 "$unit" | cut -f3)"
    s="$(cci_stage_name "$first")"
    dl="$run/download/$(basename "$unit")"
    ledger="$dl.ledger"
    mkdir -p "$dl"
    : > "$ledger"
    create_staging common_crawl_index "$s" >/dev/null
    # fd 3: clickhouse-local and the client inside the loop must not take the unit list as input.
    while IFS=$'\t' read -r crawl subset key <&3; do
        rc=0
        cci_get "$key" "$dl/file.parquet" || rc=$?
        if [ "$rc" != 0 ]; then
            [ "$rc" = 2 ] || warn "$key: download failed ($rc)"
            ok=0; break
        fi
        rows="$(cci_footer_rows "$dl/file.parquet")" || rows=""
        if ! [[ "$rows" =~ ^[0-9]+$ ]]; then warn "$key: not a readable Parquet file"; ok=0; break; fi
        qid="cci-$(printf '%s' "$key" | md5sum | cut -c1-16)-$(date -u +%s)"
        local INSERT_QUERY_ID="$qid"
        local CH_INSERT_ARGS=(--max_insert_threads 2 --min_insert_block_size_rows 0 --min_insert_block_size_bytes 536870912)
        if ! ch_insert_local "$s" "$(cci_select "$dl/file.parquet" "$crawl" "$subset")" --max_threads 4 2> "$dl/insert.err"; then
            cat "$dl/insert.err" >&2
            # 321 is a value the Parquet reader cannot represent, 395 a throwIf in cci_select: the
            # file's contents, not the source refusing us or the writer being in trouble.
            if grep -qE '^Code: (321|395)\.' "$dl/insert.err"; then bad_data=1; fi
            warn "$key: insert failed"; ok=0; break
        fi
        cat "$dl/insert.err" >&2
        written="$(inserted_rows "$qid")"
        if [ "$written" != "$rows" ]; then
            warn "$key: the footer says $rows rows and the insert wrote $written"
            touch "$run/stop"; ok=0; break
        fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$crawl" "$subset" "$key" "$(stat -c %s "$dl/file.parquet")" "$rows" >> "$ledger"
        expected=$((expected + rows))
        rm -f "$dl/file.parquet"
    done 3< "$unit"
    if [ "$ok" = 1 ]; then
        staged="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
        if [ "$staged" != "$expected" ]; then
            warn "$(basename "$unit"): staged $staged rows, the files hold $expected"
            touch "$run/stop"; ok=0
        fi
    fi
    if [ "$ok" != 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        rm -rf "$dl" "$ledger"
        cat "$unit" >> "$run/failed.tsv"
        # A unit with a value the transform refuses fails the same way every time, and stopping for
        # it kept every older crawl from loading (24 runs, 2026-12-27/28). It is left in failed.tsv,
        # which fails the run at the end, and the queue goes on - up to 50 of them, because that
        # many is a change of format and not a few bad rows.
        if [ "$bad_data" = 1 ]; then
            echo x >> "$run/bad-data"; fails="$(wc -l < "$run/bad-data")"
            if [ "$fails" -ge 50 ]; then touch "$run/stop"; warn "$fails units with unreadable values; stopping"; fi
            return 0
        fi
        # Consecutive failed units across all workers; a success truncates it. A source that has
        # started refusing turns into a run of failures, and the rest of the queue must not be burned.
        echo x >> "$run/failures"; fails="$(wc -l < "$run/failures")"
        if [ "$fails" -ge 3 ]; then touch "$run/stop"; warn "$fails units failed in a row; stopping"; fi
        return 0
    fi
    : > "$run/failures"
    # The ledger brackets the move: 'moving' says "these rows are staged in $s and about to move",
    # and cci_settle can then tell from the staging table alone whether the move happened.
    cci_ledger "$ledger" moving "$s"
    append_from_staging common_crawl_index "$s"
    cci_ledger "$ledger" loaded "$s"
    rm -rf "$dl" "$ledger"
    log "$(basename "$unit"): $(printf "%'d" "$expected") rows from $(wc -l < "$unit") files of $(head -n1 "$unit" | cut -f1,2 | tr '\t' ' ')"
}

# cci_ledger <tsv: crawl subset path bytes rows> <state> <staging>
cci_ledger() {
    awk -F'\t' -v OFS='\t' -v st="$2" -v s="$3" '{ print $1, $2, $3, $4, $5, st, s }' "$1" \
        | ch --query "INSERT INTO \`$DB\`.common_crawl_index_files (crawl, subset, path, bytes, rows, state, staging, updated)
                      SELECT *, now64(6) FROM input('crawl String, subset String, path String, bytes UInt64, rows UInt64, state String, staging String')
                      FORMAT TSV"
}

# cci_settle - finishes what a crashed run left between its two ledger writes, and drops staging
# tables nobody is going to move. Runs before any worker starts.
cci_settle() {
    local s expected n f
    while IFS=$'\t' read -r s expected; do
        [ -n "$s" ] || continue
        f="$WORK_DIR/settle.tsv"
        ch_query "SELECT crawl, subset, path, bytes, rows FROM \`$DB\`.common_crawl_index_files FINAL
                  WHERE state = 'moving' AND staging = '$s' FORMAT TSV" > "$f"
        if table_exists "$s"; then
            n="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
            if [ "$n" = "$expected" ]; then
                log "$s: staged but not moved by an interrupted run; moving it now"
                append_from_staging common_crawl_index "$s"
            elif [ "$n" = 0 ]; then
                ch_query "DROP TABLE \`$DB\`.\`$s\`"
            else
                die "$s holds $n rows and its ledger rows say $expected; resolve by hand"
            fi
        fi
        cci_ledger "$f" loaded "$s"
        rm -f "$f"
    done < <(ch_query "SELECT staging, sum(rows) FROM \`$DB\`.common_crawl_index_files FINAL
                       WHERE state = 'moving' GROUP BY staging FORMAT TSV")
    # Whatever staging is left was never ledgered as moving: a unit that died while inserting.
    for s in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'common\\_crawl\\_index\\_stage\\_%'"); do
        log "dropping $s, left by an interrupted unit"
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
    done
}

# cci_plan <listing.tsv> <units dir> - files not yet loaded, in units of CCI_FILES_PER_UNIT files
# of one crawl and subset, newest crawl first so that a reader sees whole recent crawls early.
cci_plan() {
    local listing="$1" dir="$2" have="$WORK_DIR/have.tsv" pending="$WORK_DIR/pending.tsv"
    ch_query "SELECT path FROM \`$DB\`.common_crawl_index_files FINAL WHERE state = 'loaded'" > "$have" \
        || die "could not read the ledger"
    # FILENAME, not NR == FNR: on the first run the ledger is empty, and NR == FNR would then be
    # true of every listed file.
    awk -F'\t' -v have="$have" 'FILENAME == have { done_[$1] = 1; next } !($3 in done_)' "$have" "$listing" \
        | LC_ALL=C sort -t$'\t' -k1,1r -k2,2 -k3,3 > "$pending"
    rm -rf "$dir"; mkdir -p "$dir"
    awk -F'\t' -v dir="$dir" -v per="$CCI_FILES_PER_UNIT" -v max="${CCI_MAX_UNITS:-0}" '
        { k = $1 "\t" $2
          if (k != last || n >= per) { if (max > 0 && u >= max) exit; u++; n = 0; last = k; f = sprintf("%s/%06d", dir, u) }
          print > f; n++ }' "$pending"
    log "$(wc -l < "$listing") files listed, $(wc -l < "$have") loaded, $(wc -l < "$pending") pending in $(ls "$dir" | wc -l) units of up to $CCI_FILES_PER_UNIT"
}

# cci_run_index - the whole cycle: catalogue, settle, plan, load
cci_run_index() {
    local info="$WORK_DIR/collinfo.tsv" listing="$WORK_DIR/listing.tsv" units="$WORK_DIR/units"
    export CCI_RUN_DIR="$WORK_DIR"
    cci_prefer_instance_role
    CCI_TRANSPORT_RESOLVED="$(cci_transport)"; export CCI_TRANSPORT_RESOLVED
    log "downloading over $CCI_TRANSPORT_RESOLVED, $CCI_JOBS at a time"
    # Not the blocked marker: cci_run_all clears it once, because the ranks run beside this.
    rm -f "$WORK_DIR/stop" "$WORK_DIR/failures" "$WORK_DIR/bad-data" "$WORK_DIR/failed.tsv"
    rm -rf "$WORK_DIR/download"
    cci_collinfo "$info"
    cci_listing "$info" "$listing"
    [ -n "${CCI_CRAWLS:-}" ] || cci_load_crawls "$info"
    cci_settle
    cci_plan "$listing" "$units"
    if [ -n "$(ls "$units")" ]; then
        find "$units" -type f | sort | DATASETS_NO_LOCK=1 xargs -d '\n' -P "$CCI_JOBS" -I{} \
            "$DATASET_DIR/populate/run.sh" --unit {} || true
    fi
    [ ! -e "$WORK_DIR/blocked" ] || die "Common Crawl answered 403 (blocked); stopped. Rerun later to resume."
    [ ! -e "$WORK_DIR/stop" ] || die "stopped after failures (see $WORK_DIR/failed.tsv and the log); rerun to resume"
    [ ! -s "$WORK_DIR/failed.tsv" ] || die "$(cut -f3 "$WORK_DIR/failed.tsv" | wc -l) files in failed units (see $WORK_DIR/failed.tsv); rerun to resume"
    # The ledger and the table must agree, whatever the run did.
    local l t
    l="$(ch_query "SELECT sum(rows) FROM \`$DB\`.common_crawl_index_files FINAL WHERE state = 'loaded'")"
    t="$(table_rows common_crawl_index)"
    [ "$l" = "$t" ] || die "the ledger accounts for $l rows and common_crawl_index holds $t"
}

################################################################################
# Web graph ranks
################################################################################

# cci_rank_files <out.tsv> -> release, level, url of every ranks file of every web graph release
#
# The releases come from the web-graphs page (commoncrawl.org, not the CDN). Each release's files
# are found with one HEAD on the modern layout, <release>/<level>/<release>-<level>-ranks.txt.gz,
# which 53 of the 56 releases use; only when that is a 404 is the release's index.html read, for
# the 2017 layouts (hostgraph/ranks.txt.gz, domaingraph/ranks.txt.gz, and a host-only release
# with ranks.txt.gz at its root). The first run on the writer (2026-12-01) read every index.html
# and spent 32 minutes in 503 back-offs doing it. What has been resolved is kept in
# $WORK_DIR/rank-files.cache, so a rerun asks only about releases it has not seen.
cci_rank_files() {
    local out="$1" r page="$WORK_DIR/web-graphs.html" idx="$WORK_DIR/release.html" n level u rc
    local cache="$WORK_DIR/rank-files.cache"
    curl -fsS -A "$CCI_UA" --retry 5 --max-time 120 -o "$page" "$CCI_GRAPHS" || die "could not read $CCI_GRAPHS"
    grep -oE 'hyperlinkgraph/cc-main-[0-9a-z-]+/index\.html' "$page" | sed 's|hyperlinkgraph/||; s|/index\.html||' | sort -u > "$WORK_DIR/releases.txt"
    n="$(wc -l < "$WORK_DIR/releases.txt")"
    # 56 releases on 2026-11-28.
    [ "$n" -ge 56 ] || die "the web-graphs page lists only $n releases"
    touch "$cache"
    : > "$out"
    while read -r r <&3; do
        if [ -n "${CCI_RELEASES:-}" ] && ! tr ',' '\n' <<<"$CCI_RELEASES" | grep -qx "$r"; then continue; fi
        if awk -F'\t' -v r="$r" '$1 == r { f = 1 } END { exit !f }' "$cache"; then
            awk -F'\t' -v r="$r" '$1 == r' "$cache" >> "$out"
            continue
        fi
        : > "$WORK_DIR/release.tsv"
        for level in host domain; do
            u="$CCI_BASE/projects/hyperlinkgraph/$r/$level/$r-$level-ranks.txt.gz"
            rc=0
            cci_get "$u" "$WORK_DIR/head.txt" head || rc=$?
            case "$rc" in
                0) printf '%s\t%s\t%s\n' "$r" "$level" "$u" >> "$WORK_DIR/release.tsv" ;;
                4) ;;
                2) die "Common Crawl answered 403 (blocked) while listing the web graph; stopped" ;;
                *) die "$r: could not ask for $u" ;;
            esac
            sleep 1
        done
        if [ ! -s "$WORK_DIR/release.tsv" ]; then
            rc=0
            cci_get "$CCI_BASE/projects/hyperlinkgraph/$r/index.html" "$idx" || rc=$?
            [ "$rc" != 2 ] || die "Common Crawl answered 403 (blocked) while listing the web graph; stopped"
            [ "$rc" = 0 ] || die "$r: no ranks file in the modern layout, and its index.html could not be read"
            grep -oE 'href="[^"]*ranks[^"]*\.txt\.gz"' "$idx" | sed 's/^href="//; s/"$//; s|^http://|https://|' | while read -r u; do
                case "$u" in
                    */host/*|*/hostgraph/*|*-hostgraph/ranks.txt.gz) level=host ;;
                    */domain/*|*/domaingraph/*) level=domain ;;
                    *) die "$r: cannot tell the level of $u" ;;
                esac
                printf '%s\t%s\t%s\n' "$r" "$level" "$u"
            done >> "$WORK_DIR/release.tsv"
            [ -s "$WORK_DIR/release.tsv" ] || die "$r: no ranks file in the modern layout or in its index.html"
            sleep 1
        fi
        cat "$WORK_DIR/release.tsv" >> "$out"
        cat "$WORK_DIR/release.tsv" >> "$cache"
    done 3< "$WORK_DIR/releases.txt"
    rm -f "$WORK_DIR/release.tsv" "$WORK_DIR/head.txt"
    [ -s "$out" ] || die "no ranks files found"
    log "web graph: $(cut -f1 "$out" | sort -u | wc -l) releases, $(wc -l < "$out") ranks files"
}

# cci_ranks_select <release> <level> - one ranks file, on stdin as LineAsString, by position.
#
# Read as lines and split, not as TSV: the header names changed (hc_pos in 2017, harmonicc_pos
# since), the domain files gained a sixth column (n_hosts) in 2017-18, and one 2017 file pads its
# rank with spaces ("1     "). Strict conversions: a shifted column fails the load.
cci_ranks_select() {
    local name rev extra="" fields=5
    if [ "$2" = domain ]; then
        name=domain rev=domain_rev fields='5, 6'
        extra=", if(length(f) >= 6, toUInt32(trimBoth(f[6])), NULL) AS n_hosts"
    else
        name=host rev=host_rev
    fi
    cat <<SQL
SELECT f[5] AS $rev, '$1' AS release,
       arrayStringConcat(arrayReverse(splitByChar('.', f[5])), '.') AS $name,
       toUInt64(trimBoth(f[1])) AS harmonicc_pos, toFloat64(trimBoth(f[2])) AS harmonicc_val,
       toUInt64(trimBoth(f[3])) AS pr_pos, toFloat64(trimBoth(f[4])) AS pr_val
       $extra
FROM (SELECT splitByChar('\t', line) AS f FROM table WHERE NOT startsWith(line, '#'))
WHERE throwIf(length(f) NOT IN ($fields), 'unexpected number of fields') = 0
SQL
}

# cci_load_ranks <release> <level> <url> - returns non-zero when the release failed (to be retried
# by the next run); dies when the source is refusing us.
#
# Streamed, not downloaded: the files are 0.5-79 GB of gzip (684 GB in all - the 2017 host graphs
# ranked every host ever seen, 5 billion of them), far more than the machine's scratch disk. A
# broken stream is a curl or gzip error under pipefail, and a complete one is proved afterwards by
# the ranks themselves: a whole ranking runs 1..N in both orders, and a file cut short does not.
# cci_ranks_stream <url> - the whole file on stdout, from s3://commoncrawl when the transport is S3
cci_ranks_stream() {
    if [ "$CCI_TRANSPORT_RESOLVED" = s3 ]; then
        aws s3 cp --only-show-errors "$CCI_S3/${1#"$CCI_BASE"/}" -
    else
        curl -fsS -A "$CCI_UA" --connect-timeout 30 --max-time 86400 "$1"
    fi
}

cci_load_ranks() {
    local r="$1" level="$2" u="$3" t s rows header bytes qid ledger rc attempt streamed=0
    local probe="$WORK_DIR/ranks-probe"
    t="common_crawl_${level}_ranks"
    # 5,111,322,247 hosts, and the rank columns are UInt32: every rank past 4,294,967,295 wraps
    # around. The check of the ranks below refuses it, but only after streaming 74 GB, and it used
    # to end the run before the releases after it. Loads once the columns are UInt64.
    if [ "$r $level" = "cc-main-2017-aug-sep-oct host" ] \
        && [ "$(ch_query "SELECT count() FROM system.columns WHERE database = '$DB' AND table = '$t'
                          AND name IN ('harmonicc_pos', 'pr_pos') AND type = 'UInt64'")" != 2 ]; then
        warn "$r $level: 5.1 billion ranks do not fit the UInt32 columns of $t; not loaded"
        return 1
    fi
    s="common_crawl_ranks_stage_${level}_$(printf '%s' "$r" | md5sum | cut -c1-12)"
    # Every request through cci_get, so a 503 is waited out and a 403 stops everything - the
    # first writer run (2026-12-01) took a 503 on the header read for an empty header and died.
    # Over S3 (the instance role, CCI_TRANSPORT=auto) the same three reads go to s3://commoncrawl:
    # the CDN's 503s cost hours of the ranks load on 2026-12-03, the bucket has none.
    if [ "$CCI_TRANSPORT_RESOLVED" = s3 ]; then
        bytes="$(aws s3api head-object --bucket "${CCI_S3#s3://}" --key "${u#"$CCI_BASE"/}" --query ContentLength --output text)" \
            || { warn "$r $level: head-object ${u#"$CCI_BASE"/} failed"; return 1; }
    else
    rc=0; cci_get "$u" "$probe" head || rc=$?
    [ "$rc" != 2 ] || die "Common Crawl answered 403 (blocked); stopped. Rerun later to resume."
    [ "$rc" = 0 ] || { warn "$r $level: HEAD $u failed ($rc)"; return 1; }
    bytes="$(tr -d '\r' < "$probe" | sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' | tail -n1)"
    fi
    [ -n "$bytes" ] || { warn "$r $level: no Content-Length for $u"; return 1; }
    # The header, from the first 64 KB. Positions are what is read; the names say whether the
    # columns are still the ones expected. The 2017 files say hc_pos, later ones harmonicc_pos.
    if [ "$CCI_TRANSPORT_RESOLVED" = s3 ]; then
        aws s3api get-object --bucket "${CCI_S3#s3://}" --key "${u#"$CCI_BASE"/}" --range bytes=0-65535 "$probe" >/dev/null \
            || { warn "$r $level: could not read the first 64 KB of ${u#"$CCI_BASE"/}"; return 1; }
    else
    rc=0; cci_get "$u" "$probe" 0-65535 || rc=$?
    [ "$rc" != 2 ] || die "Common Crawl answered 403 (blocked); stopped. Rerun later to resume."
    [ "$rc" = 0 ] || { warn "$r $level: could not read the first 64 KB of $u ($rc)"; return 1; }
    fi
    # gzip complains about the cut-off stream; the first line is all that is wanted.
    header="$(gzip -dc < "$probe" 2>/dev/null | head -n1 || true)"
    rm -f "$probe"
    case "$level:$header" in
        host:$'#hc_pos\t#hc_val\t#pr_pos\t#pr_val\t#host_rev'|host:$'#harmonicc_pos\t#harmonicc_val\t#pr_pos\t#pr_val\t#host_rev') ;;
        domain:$'#hc_pos\t#hc_val\t#pr_pos\t#pr_val\t#host_rev'|domain:$'#harmonicc_pos\t#harmonicc_val\t#pr_pos\t#pr_val\t#host_rev\t#n_hosts') ;;
        *) die "$r $level: unexpected header: $header" ;;
    esac
    # The stream itself cannot be resumed; a failed one is dropped and started again, after asking
    # with a HEAD (through cci_get) whether the CDN is merely slow (503: waited out) or refusing.
    for attempt in 1 2 3; do
        create_staging "$t" "$s" >/dev/null
        qid="ccr-$level-$(printf '%s' "$r" | md5sum | cut -c1-12)-$(date -u +%s)"
        log "$r $level: streaming $(numfmt --to=iec "$bytes") from $u (attempt $attempt)"
        if cci_ranks_stream "$u" | gzip -dc \
             | ch_local --input-format LineAsString --structure 'line String' \
                        --query "$(cci_ranks_select "$r" "$level") FORMAT Native" \
             | ch --max_insert_threads 2 --query_id "$qid" --query "INSERT INTO \`$DB\`.\`$s\` FORMAT Native"; then
            streamed=1; break
        fi
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS" || true
        warn "$r $level: the stream or the insert failed (attempt $attempt)"
        if [ "$CCI_TRANSPORT_RESOLVED" != s3 ]; then
            rc=0; cci_get "$u" "$probe" head || rc=$?
            rm -f "$probe"
            [ "$rc" != 2 ] || die "Common Crawl answered 403 (blocked); stopped. Rerun later to resume."
        fi
        sleep $((attempt * 60))
    done
    [ "$streamed" = 1 ] || { warn "$r $level: three streams failed; the next run retries it"; return 1; }
    rows="$(table_rows "$s")"
    [ "$(inserted_rows "$qid")" = "$rows" ] || die "$r $level: the insert reports a different row count than the staging table holds"
    # Both rankings from 1 to the row count: a file cut short is missing its tail ranks, a doubled
    # one has twice the rows. (uniqExact would be stricter and needs ~40 GB on 5 billion rows.)
    [ "$(ch_query "SELECT min(harmonicc_pos) = 1 AND max(harmonicc_pos) = count()
                          AND min(pr_pos) = 1 AND max(pr_pos) = count() FROM \`$DB\`.\`$s\`")" = 1 ] \
        || die "$r $level: the ranks are not 1..$rows"
    ledger="$WORK_DIR/ranks-ledger.tsv"
    printf '%s\t%s\t%s\t%s\t%s\n' "$level" "$r" "$u" "$bytes" "$rows" > "$ledger"
    cci_ranks_ledger "$ledger" moving "$s"
    append_from_staging "$t" "$s"
    cci_ranks_ledger "$ledger" loaded "$s"
    rm -f "$ledger"
    log "$r $level: $(printf "%'d" "$rows") ranks"
}

# cci_release_month <release> -> YYYY-MM-01 of the last month in its name
# cc-main-2026-sep-oct-nov -> 2026-11-01; cc-main-2025-26-dec-jan-feb -> 2026-02-01 (the second
# year when there are two); cc-main-2017-feb-mar-apr-hostgraph -> 2017-04-01; cc-main-2018-jan.
cci_release_month() {
    python3 -I -c '
import re, sys
m = re.fullmatch(r"cc-main-(\d{4})(?:-(\d{2}))?((?:-[a-z]{3})+)(?:-hostgraph)?", sys.argv[1])
if not m:
    sys.exit("cannot read the months of release " + sys.argv[1])
months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
last = m.group(3).split("-")[-1]
year = int(m.group(1)) if not m.group(2) else int(m.group(1)[:2] + m.group(2))
print("%04d-%02d-01" % (year, months.index(last) + 1))
' "$1"
}

cci_ranks_ledger() {
    local month
    month="$(cci_release_month "$(cut -f2 "$1" | head -n1)")" || die "cannot date the release in $1"
    awk -F'\t' -v OFS='\t' -v st="$2" -v s="$3" -v m="$month" '{ print $1, $2, m, $3, $4, $5, st, s }' "$1" \
        | ch --query "INSERT INTO \`$DB\`.common_crawl_ranks_files (level, release, last_month, url, bytes, rows, state, staging, updated)
                      SELECT *, now64(6) FROM input('level String, release String, last_month Date, url String, bytes UInt64, rows UInt64, state String, staging String')
                      FORMAT TSV"
}

# cci_settle_ranks - the same settlement as cci_settle, for the ranks tables
cci_settle_ranks() {
    local level r u bytes rows s n
    while IFS=$'\t' read -r level r u bytes rows s; do
        [ -n "$s" ] || continue
        if table_exists "$s"; then
            n="$(table_rows "$s")"
            if [ "$n" = "$rows" ]; then append_from_staging "common_crawl_${level}_ranks" "$s"
            elif [ "$n" = 0 ]; then ch_query "DROP TABLE \`$DB\`.\`$s\`"
            else die "$s holds $n rows and its ledger row says $rows; resolve by hand"; fi
        fi
        printf '%s\t%s\t%s\t%s\t%s\n' "$level" "$r" "$u" "$bytes" "$rows" > "$WORK_DIR/settle-ranks.tsv"
        cci_ranks_ledger "$WORK_DIR/settle-ranks.tsv" loaded "$s"
    done < <(ch_query "SELECT level, release, url, bytes, rows, staging FROM \`$DB\`.common_crawl_ranks_files FINAL
                       WHERE state = 'moving' FORMAT TSV")
    rm -f "$WORK_DIR/settle-ranks.tsv"
    for s in $(ch_query "SELECT name FROM system.tables WHERE database = '$DB' AND name LIKE 'common\\_crawl\\_ranks\\_stage\\_%'"); do
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
    done
}

# cci_run_ranks - every release and level not yet loaded, one at a time
cci_run_ranks() {
    local files="$WORK_DIR/rank-files.tsv" have="$WORK_DIR/ranks-have.tsv" r level u
    cci_prefer_instance_role
    CCI_TRANSPORT_RESOLVED="$(cci_transport)"; export CCI_TRANSPORT_RESOLVED
    log "web graph ranks: streaming over $CCI_TRANSPORT_RESOLVED"
    export CCI_RUN_DIR="$WORK_DIR"
    cci_rank_files "$files"
    cci_settle_ranks
    ch_query "SELECT release, level FROM \`$DB\`.common_crawl_ranks_files FINAL WHERE state = 'loaded' FORMAT TSV" > "$have"
    # Newest release first: those are the ones people look up, and the 2017-18 host files are the
    # giants (79, 41 and 31 GB).
    awk -F'\t' -v have="$have" 'FILENAME == have { d[$1 "\t" $2] = 1; next } !(($1 "\t" $2) in d)' "$have" "$files" \
        | while IFS=$'\t' read -r r level u; do printf '%s\t%s\t%s\t%s\n' "$(cci_release_month "$r")" "$r" "$level" "$u"; done \
        | sort -r | cut -f2- > "$WORK_DIR/ranks-pending.tsv"
    log "web graph: $(wc -l < "$WORK_DIR/ranks-pending.tsv") ranks files to load"
    local failed=0
    # fd 3, so that nothing inside the loop can read the list as its own stdin.
    while IFS=$'\t' read -r r level u <&3; do
        cci_load_ranks "$r" "$level" "$u" || failed=$((failed + 1))
        # A run of failures is the CDN refusing us in a way that is not a 403.
        [ "$failed" -lt 3 ] || die "three web graph files failed; stopped. Rerun to resume."
    done 3< "$WORK_DIR/ranks-pending.tsv"
    [ "$failed" = 0 ] || die "$failed web graph file(s) failed; the next run retries them"
}

# cci_run_all - the index and the ranks side by side, failing at the end if either failed.
#
# They used to run one after the other, ranks first, and the first writer run (2026-12-01) died in
# the ranks listing and never reached the index. Now a ranks failure cannot hold up the 32 TB index,
# nor the other way round, and the run still exits non-zero for either. They share the blocked
# marker: a 403 to either stops both. Three connections to the CDN in all (CCI_JOBS + 1).
# Background jobs rather than `( ... ) || rc=$?`: a subshell on the left of || runs with errexit
# off, so a failing command inside it would be carried past instead of stopping it.
cci_run_all() {
    local ranks_pid="" index_pid="" ranks_rc=0 index_rc=0
    rm -f "$WORK_DIR/blocked"
    if [ "${CCI_SKIP_RANKS:-0}" != 1 ]; then cci_run_ranks & ranks_pid=$!; fi
    if [ "${CCI_SKIP_INDEX:-0}" != 1 ]; then cci_run_index & index_pid=$!; fi
    [ -z "$index_pid" ] || wait "$index_pid" || index_rc=$?
    [ -z "$ranks_pid" ] || wait "$ranks_pid" || ranks_rc=$?
    [ "$index_rc" = 0 ] && [ "$ranks_rc" = 0 ] \
        || die "index exited with $index_rc, web graph ranks with $ranks_rc (see the log above); rerun to resume"
}
