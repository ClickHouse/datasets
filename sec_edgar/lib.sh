# SEC EDGAR: the filing index since 1993, insider transactions (Forms 3, 4, 5), institutional
# holdings (Form 13F), private placements (Form D) and the company register.
#
# https://www.sec.gov/ - public domain. "Information presented on www.sec.gov is considered public
# information and may be copied or further distributed by users of the web site without the SEC's
# permission" (https://www.sec.gov/privacy).
#
# Four publications, loaded four ways:
#
#   filings     https://www.sec.gov/Archives/edgar/full-index/<year>/QTR<n>/master.gz
#               One file per quarter since 1993Q1, 136 of them, 345 MB gzipped, 27.5 M rows. The
#               SEC regenerates the files - every one of them carried a Last-Modified of the same
#               night when this was written - so the update compares each file's ETag (the MD5 of
#               its body, checked against the download) with the local copy, fetches what moved,
#               and rebuilds the whole table from the local copies through a staging table. A
#               rebuild cannot double anything, which is the point.
#   insider     https://www.sec.gov/data-research/sec-markets-data/insider-transactions-data-sets
#   13f         https://www.sec.gov/data-research/sec-markets-data/form-13f-data-sets
#   formd       https://www.sec.gov/data-research/sec-markets-data/form-d-data-sets
#               One zip per quarter (13F: per three-month window since 2024), each holding six to
#               eight tab-separated tables. The unit of work is one zip, and every table of it
#               loads or none does. Published once, never revised; the update appends new zips.
#   companies   https://www.sec.gov/Archives/edgar/daily-index/bulkdata/submissions.zip
#               The JSON the SEC's submissions API serves, one file per CIK, rebuilt nightly by
#               the SEC: 995 k filers with their current name, former names, SIC, addresses,
#               tickers and exchanges. Rebuilt in full whenever the zip's ETag changes.
#
# The SEC wants to know who is asking. Requests without a User-Agent naming the requester and a
# contact address are refused with 403, and the published limit is ten requests a second "regardless
# of the number of machines". Every request here goes through sec_curl, which sends SEC_UA and
# sleeps SEC_PAUSE afterwards; with one job that is at most about six requests a second.
#
# A refusal is not a per-unit failure. The SEC answers an over-limit client with 403 ("Request
# Rate Threshold Exceeded") for every request for the next ten minutes, so a loader that warned
# and moved on would burn its whole queue and report success with the archive half loaded. A 403
# or 429 on a URL the SEC itself listed raises $STATE_DIR/sec-blocked and stops the run; every
# worker checks the marker before it makes a request, and the parent dies on it.

SEC_UA="${SEC_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"
SEC_WWW="https://www.sec.gov"
SEC_PAUSE="${SEC_PAUSE:-0.15}"
# Units are small (a quarter of insider forms is 10 MB, the largest 13F window 100 MB) and the
# insert is the slow part. One at a time by default, for the writer's memory as much as the
# SEC's patience; SEC_JOBS=2 is the most this should ever be.
SEC_JOBS="${SEC_JOBS:-1}"
SEC_FIRST_YEAR="${SEC_FIRST_YEAR:-1993}"

# The SEC's TSVs are not quite TSV - the same as sec_financials. A field containing a tab or a
# quote is wrapped in double quotes CSV-style (with quotes doubled inside), and backslashes are
# literal: `GLADSTONE INVESTMENT CORPORATION\DE`. TabSeparated would read those backslashes as
# escapes and TabSeparatedRaw would split the quoted tab; CustomSeparated with a tab delimiter and
# CSV escaping does neither. Verified on every file of every zip of all three publications: the
# parsed row count equals the line count, header excluded.
#
# input_format_with_names_use_header = 0 reads the columns by position. The header is still read,
# by sec_columns, which maps every column the loader wants to its position in that file and stops
# on a header it does not recognise - so a column the SEC renames or inserts cannot shift the
# others or come back empty without anyone noticing.
SEC_FMT=(--format_custom_field_delimiter=$'\t' --format_custom_escaping_rule=CSV
         --format_custom_row_before_delimiter= --format_custom_row_after_delimiter=$'\n'
         --format_custom_row_between_delimiter= --input_format_with_names_use_header=0)

################################################################################
# HTTP
################################################################################

sec_blocked() { [ -e "$STATE_DIR/sec-blocked" ]; }

# sec_curl <url> <dest> [curl options] -> 0 fetched, 1 not there, 2 failed; dies on a block.
#
# No --retry-all-errors: curl's --retry already covers timeouts and 5xx, and retrying a 403 or a
# 429 is more requests at the moment the SEC has asked for fewer. --http1.1 because sec.gov's
# HTTP/2 drops long transfers with PROTOCOL_ERROR (see edgar_logs).
#
# A 403 is ambiguous. It is what a blocked client gets, and it is also what the Archives tree
# answers for an object that does not exist - full-index/2027/QTR1/master.gz is a 403, not a
# 404. So a 403 is followed by one request for a file that certainly exists: if that is refused
# too, this client is blocked; if it is served, the first file is simply not there.
SEC_PROBE_URL="${SEC_PROBE_URL:-https://www.sec.gov/Archives/edgar/full-index/1993/QTR1/master.gz}"
sec_curl() {
    local url="$1" dest="$2" code; shift 2
    sec_blocked && die "the SEC refused an earlier request in this run ($(cat "$STATE_DIR/sec-blocked")); stopping"
    code="$(curl -sS --http1.1 -A "$SEC_UA" --retry 3 --retry-delay 20 --connect-timeout 30 \
                 --max-time 3600 -o "$dest" -w '%{http_code}' "$@" "$url" 2>/dev/null)" || code="${code:-000}"
    echo "$code" > "$WORK_DIR/last-http-code"
    sleep "$SEC_PAUSE"
    case "$code" in
        200) return 0 ;;
        404) rm -f "$dest"; return 1 ;;
        403|429)
            rm -f "$dest"
            if [ "$code" = 403 ] && [ "$url" != "$SEC_PROBE_URL" ] \
               && [ "$(curl -sS --http1.1 -A "$SEC_UA" -I -o /dev/null -w '%{http_code}' --max-time 60 "$SEC_PROBE_URL" 2>/dev/null)" = 200 ]; then
                sleep "$SEC_PAUSE"
                return 1
            fi
            printf '%s %s %s\n' "$(date -u +%FT%TZ)" "$code" "$url" > "$STATE_DIR/sec-blocked"
            die "the SEC answered $code for $url; it limits clients to ten requests a second and blocks for about ten minutes. Stopping rather than burning the queue - remove $STATE_DIR/sec-blocked and run again later" ;;
        *) rm -f "$dest"; return 2 ;;
    esac
}

# sec_fingerprint <url> -> what identifies the current version of an object, from one HEAD:
#   etag:<etag>                     when the SEC sends an ETag. For a file uploaded in one piece
#                                   (every master.gz) that is the MD5 of its body; for a multipart
#                                   upload (submissions.zip) "<md5 of the part MD5s>-<parts>",
#                                   which only identifies a version.
#   lm:<Last-Modified>|len:<bytes>  when it does not.
# Returns 0 with the fingerprint, 1 when the object is not there, 2 when the request failed
# (a timeout, a reset, a 5xx after curl's own retries, or a 200 with neither header) - the
# caller decides whether to try again. A block is not returned at all: sec_curl raises the marker
# and dies, and because this runs in a command substitution the die only ends the subshell, so
# callers must check sec_blocked afterwards (sec_head_retry does).
#
# The three used to be one. On the writer's first run, 2026-11-30 09:44, the HEAD for
# 2025Q4/master.gz failed after 131 quarters had gone through, every failure came back as
# "missing", and the run died with "no ETag" for a file that was there with an ETag the next
# minute and has been since. What the SEC answered was not recorded; it is now.
sec_fingerprint() {
    local h et lm len rc=0
    sec_curl "$1" "$WORK_DIR/head.$$" -I || rc=$?
    [ "$rc" = 0 ] || { rm -f "$WORK_DIR/head.$$"; return "$rc"; }
    h="$(tr -d '\r' < "$WORK_DIR/head.$$")"
    rm -f "$WORK_DIR/head.$$"
    et="$(sed -n -E 's/^[Ee][Tt][Aa][Gg]: *(W\/)?"?([0-9A-Za-z-]+)"?$/\2/p' <<<"$h" | tail -n1)"
    if [ -n "$et" ]; then echo "etag:$et"; return 0; fi
    lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.+)$/\1/p' <<<"$h" | tail -n1)"
    len="$(sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+)$/\1/p' <<<"$h" | tail -n1)"
    if [ -n "$lm" ] && [ -n "$len" ]; then echo "lm:$lm|len:$len"; return 0; fi
    return 2
}

# sec_head_retry <url> [tries] -> sec_fingerprint, asked again when it fails or says "not there".
# For objects that must exist. A transient refusal of one object - the Archives tree answers 403
# for a missing object, so a hiccup looks like absence - costs a minute and a half of waiting
# instead of the run. Four tries, 15, 30 and 60 seconds apart; a real block is still a block.
sec_head_retry() {
    local url="$1" tries="${2:-${SEC_HEAD_TRIES:-4}}" i rc fp
    for ((i = 1; i <= tries; i++)); do
        rc=0; fp="$(sec_fingerprint "$url")" || rc=$?
        sec_blocked && die "the SEC refused requests ($(cat "$STATE_DIR/sec-blocked")); stopping. Remove the marker and run again later"
        if [ "$rc" = 0 ]; then echo "$fp"; return 0; fi
        [ "$i" -lt "$tries" ] || break
        warn "HEAD $url: $( [ "$rc" = 1 ] && echo 'not there' || echo 'failed'), HTTP $(cat "$WORK_DIR/last-http-code" 2>/dev/null || echo '?'); trying again in $((15 << (i - 1))) s"
        sleep $((15 << (i - 1)))
    done
    return "$rc"
}

# sec_md5_of <fingerprint> - the MD5 an ETag fingerprint promises for the body, or nothing
sec_md5_of() { [[ "$1" =~ ^etag:([0-9a-f]{32})$ ]] && echo "${BASH_REMATCH[1]}"; true; }

################################################################################
# Mapping a TSV's header to the table's columns
################################################################################

# A spec is one line per output column:
#
#     <column> <conversion> [<SOURCE NAME>[|<ALTERNATIVE>...][?]]
#
# The source defaults to the column name in upper case. `?` marks a column some files do not
# have (AFF10B5ONE arrived in 2023); it is read as an empty string there. Alternatives cover a
# renamed header: the insider data sets' readme calls a column EQUITY_SWAP_INVOLVED_FN that every
# file spells EQUITY_SWAP_TRANS_CD_FN.
#
# Conversions - every column is read as a String and converted here, never inferred:
#   s    as is                          t    trimmed
#   lc   trimmed, for LowCardinality    cik  UInt32, 0 if empty
#   u64  UInt64, 0 if empty             i    Nullable(Int64)
#   n    Nullable(Float64)              b    Nullable(Bool): 1/true/Y and 0/false/N, else NULL
#   d    Nullable(Date32) from DD-MON-YYYY or YYYY-MM-DD[ hh:mm:ss], NULL outside 1900-2299
#   D    the same, 1970-01-01 when missing - for sort keys; the monitor asserts there are none
#   iso  the same as d; the name says which spelling the SEC's readme promises
#
# Both spellings, because the SEC changed its mind: about half of the Form D zips (all of 2008
# and 2009 among them) write FILING_DATE as 2008-05-30 06:01:00 and the rest as 30-MAY-2008,
# under the same header. Read with only the second format, 419,367 filings came out undated.
#
# Dates outside 1900-2299 become NULL rather than a clamped value. Filers type years like 0012
# and 2500 into Forms 4 (71 transaction dates outside it in the 2006-2026 archive), and Date32
# saturates silently - the trap that put 145 facts of sec_financials on 2149-06-06.
sec_conv() {
    local conv="$1" x="$2"
    case "$conv" in
        s)   printf '%s' "$x" ;;
        t|lc) printf 'trimBoth(%s)' "$x" ;;
        cik) printf 'toUInt32OrZero(trimBoth(%s))' "$x" ;;
        u64) printf 'toUInt64OrZero(trimBoth(%s))' "$x" ;;
        i)   printf 'toInt64OrNull(trimBoth(%s))' "$x" ;;
        n)   printf 'toFloat64OrNull(trimBoth(%s))' "$x" ;;
        b)   printf "multiIf(lower(trimBoth(%s)) IN ('1', 'true', 'y', 'yes'), true, lower(trimBoth(%s)) IN ('0', 'false', 'n', 'no'), false, NULL)" "$x" "$x" ;;
        d|D|iso)
            local p e
            p="coalesce(parseDateTime64InJodaSyntaxOrNull(trimBoth($x), 'dd-MMM-yyyy'), parseDateTime64InJodaSyntaxOrNull(substring(trimBoth($x), 1, 10), 'yyyy-MM-dd'))"
            e="if(ifNull(toYear($p), 0) BETWEEN 1900 AND 2299, toDate32($p), NULL)"
            if [ "$conv" = D ]; then printf "ifNull(%s, toDate32('1970-01-01'))" "$e"; else printf '%s' "$e"; fi ;;
        *) die "sec_conv: unknown conversion '$conv'" ;;
    esac
}

# sec_columns <file> <spec> [<prefix> [partial]] -> "<expr> AS <prefix><column>" per line
# Dies on a required column the header lacks, and - unless the spec is a partial one, the few
# columns of SUBMISSION.tsv joined onto another table - on a header column the spec does not know.
sec_columns() {
    local file="$1" spec="$2" prefix="${3:-}" partial="${4:-}" header map line col conv src p x
    header="$(head -n 1 "$file" | tr -d '\r')"
    [ -n "$header" ] || die "$(basename "$file"): empty header"
    # "<position> <column> <conversion>" per spec line, or a complaint on stderr.
    map="$(awk -v hdr="$header" -v file="$(basename "$file")" -v partial="$partial" '
        BEGIN { n = split(hdr, h, "\t"); for (i = 1; i <= n; i++) pos[h[i]] = i }
        /^[[:space:]]*(#|$)/ { next }
        {
            col = $1; conv = $2; src = (NF >= 3 ? $3 : toupper(col)); opt = 0
            if (src ~ /\?$/) { opt = 1; sub(/\?$/, "", src) }
            k = split(src, alt, "|"); p = 0
            for (j = 1; j <= k; j++) if (alt[j] in pos) { p = pos[alt[j]]; break }
            if (!p && !opt) { printf "%s: the header has no %s\n", file, src > "/dev/stderr"; bad = 1; next }
            if (p) used[p] = 1
            print p, col, conv
        }
        END {
            if (partial == "") for (i = 1; i <= n; i++) if (!(i in used)) { printf "%s: unknown column %s - add it to the spec and the table\n", file, h[i] > "/dev/stderr"; bad = 1 }
            exit bad
        }' <<<"$spec")" || die "$(basename "$file"): the header does not match what the loader reads"
    while read -r p col conv; do
        if [ "$p" = 0 ]; then x="''"; else x="c$p"; fi
        printf '%s AS `%s%s`,\n' "$(sec_conv "$conv" "$x")" "$prefix" "$col"
    done <<<"$map" | sed '$ s/,$//'
}

# sec_structure <file> -> "c1 String, c2 String, ..." for every column of its header
sec_structure() {
    head -n 1 "$1" | tr -d '\r' | awk -F'\t' '{ for (i = 1; i <= NF; i++) printf "%sc%d String", (i > 1 ? ", " : ""), i }'
}

# sec_position <file> <SOURCE NAME> -> 1-based position in the header
sec_position() {
    head -n 1 "$1" | tr -d '\r' | awk -F'\t' -v n="$2" '{ for (i = 1; i <= NF; i++) if ($i == n) { print i; exit } }'
}

# sec_source_rows <file> - data rows, which is lines less the header. Every line is a record:
# no field of any of these files contains a newline (checked on all 212 zips, 2026-11-28).
sec_source_rows() { echo $(( $(wc -l < "$1") - 1 )); }

################################################################################
# The filing index (full-index/master.gz)
################################################################################

# sec_index_quarters - 1993Q1 to the quarter in progress, one per line as "<year> <quarter>"
sec_index_quarters() {
    local y q now_y now_q
    now_y="$(date -u +%Y)"; now_q=$(( ($(date -u +%-m) - 1) / 3 + 1 ))
    for y in $(seq "$SEC_FIRST_YEAR" "$now_y"); do
        for q in 1 2 3 4; do
            [ "$y" = "$now_y" ] && [ "$q" -gt "$now_q" ] && break
            echo "$y $q"
        done
    done
}

# A master.idx data line, strictly: CIK|name|form|YYYY-MM-DD|edgar/data/<cik>/<accession>.txt.
# Every line of every file is either this or one of the eleven lines of the file's preamble
# (description, four blank lines, the column names and a rule) - checked over the whole archive,
# and checked again on every build, because a line that matched neither would otherwise vanish.
SEC_INDEX_ROW='^[0-9]+\\|[^|]*\\|[^|]*\\|[0-9]{4}-[0-9]{2}-[0-9]{2}\\|edgar/data/[0-9]+/[0-9]{10}-[0-9]{2}-[0-9]{6}\\.txt$'

sec_index_select() {
    cat <<SQL
SELECT
    toUInt32(f[1]) AS cik,
    f[2] AS company,
    f[3] AS form,
    toDate32(f[4]) AS date_filed,
    extract(f[5], '([0-9]{10}-[0-9]{2}-[0-9]{6})\\\\.txt\$') AS accession_number,
    extract(_file, '^([0-9]{4}Q[1-4])') AS quarter
FROM (SELECT splitByChar('|', line) AS f, _file FROM file('$1', LineAsString) WHERE match(line, '$SEC_INDEX_ROW'))
SQL
}

# sec_index_run [force] - fetch the quarters whose fingerprint moved, rebuild if any did, record
# the build.
#
# A local copy is current when its recorded fingerprint (<file>.fp, written after a download)
# equals the one the SEC gives now, or - for a copy without one, as every copy made before the
# .fp files existed is - when its MD5 equals the ETag. An ETag that is an MD5 is also checked
# against the body that arrives. Without an ETag the fingerprint is Last-Modified and the size,
# which the SEC sets on every regeneration, so the cost of falling back is a few unnecessary
# downloads, never a missed change.
sec_index_run() {
    local force="${1:-0}" src y q f url fp md5 changed=0 n=0 staging qid staged rows now counts rc
    local current; current="$(sec_index_quarters | tail -n 1)"
    src="$WORK_DIR/index"
    mkdir -p "$src"
    while read -r y q; do
        f="$src/${y}Q$q.gz"
        url="$SEC_WWW/Archives/edgar/full-index/$y/QTR$q/master.gz"
        # A quarter's directory appears with its first business day's index, so for the first
        # days of January, April, July and October the quarter in progress may not exist yet.
        # Asked once; every other quarter must exist and is asked until it answers.
        if [ "$y $q" = "$current" ] && [ "$(date -u +%-d)" -le 10 ] \
           && [ $(( ($(date -u +%-m) - 1) % 3 )) = 0 ]; then
            rc=0; fp="$(sec_fingerprint "$url")" || rc=$?
            sec_blocked && die "the SEC refused requests ($(cat "$STATE_DIR/sec-blocked")); stopping"
            if [ "$rc" = 1 ]; then
                log "${y}Q$q: not published yet"
                rm -f "$f" "$f.fp"
                continue
            fi
            [ "$rc" = 0 ] || { rc=0; fp="$(sec_head_retry "$url")" || rc=$?; }
        else
            rc=0; fp="$(sec_head_retry "$url")" || rc=$?
        fi
        sec_blocked && die "the SEC refused requests ($(cat "$STATE_DIR/sec-blocked")); stopping"
        [ "$rc" = 0 ] || die "${y}Q$q: no answer for $url after ${SEC_HEAD_TRIES:-4} tries (last HTTP status $(cat "$WORK_DIR/last-http-code" 2>/dev/null || echo '?'), $( [ "$rc" = 1 ] && echo 'read as not there' || echo 'failed'))"
        n=$((n + 1))
        md5="$(sec_md5_of "$fp")"
        if [ -s "$f" ]; then
            if [ -s "$f.fp" ] && [ "$(cat "$f.fp")" = "$fp" ]; then continue; fi
            if [ -n "$md5" ] && [ "$(md5sum < "$f" | cut -d' ' -f1)" = "$md5" ]; then
                echo "$fp" > "$f.fp"; continue
            fi
        fi
        sec_curl "$url" "$f.part" || die "${y}Q$q: download failed (HTTP $(cat "$WORK_DIR/last-http-code" 2>/dev/null || echo '?'))"
        if [ -n "$md5" ] && [ "$(md5sum < "$f.part" | cut -d' ' -f1)" != "$md5" ]; then
            # The SEC was replacing the file between the HEAD and the GET (2007Q2 on 12-17, 1997Q4
            # on 01-02). Ask for both again, once.
            sleep 60
            fp="$(sec_head_retry "$url")" || die "${y}Q$q: no answer for $url"
            md5="$(sec_md5_of "$fp")"
            sec_curl "$url" "$f.part" || die "${y}Q$q: download failed"
        fi
        [ -z "$md5" ] || [ "$(md5sum < "$f.part" | cut -d' ' -f1)" = "$md5" ] || die "${y}Q$q: the body does not match its ETag"
        gzip -t "$f.part" 2>/dev/null || die "${y}Q$q: the download is not a complete gzip file"
        mv "$f.part" "$f"
        echo "$fp" > "$f.fp"
        changed=$((changed + 1))
    done < <(sec_index_quarters)
    [ "$n" -ge 130 ] || die "only $n quarterly index files; expected one per quarter since 1993"
    log "filing index: $n quarterly files, $changed changed"

    if [ "$changed" = 0 ] && [ "$force" != 1 ] && \
       [ "$(ch_query "SELECT count() FROM \`$DB\`.sec_edgar_index_files")" != 0 ]; then
        log "filing index: nothing changed"
        return 0
    fi

    # Every line is a row or the preamble. Counted independently of the SELECT that loads them,
    # so a line the row pattern does not match is a failed build rather than a missing filing.
    counts="$WORK_DIR/index-counts.tsv"
    ch_local -q "
        SELECT extract(_file, '^([0-9]{4}Q[1-4])') AS quarter, countIf(is_row) AS rows, countIf(NOT is_row) AS other
        FROM (SELECT _file, match(line, '$SEC_INDEX_ROW') AS is_row FROM file('$src/*.gz', LineAsString))
        GROUP BY quarter ORDER BY quarter FORMAT TSV" > "$counts" || die "could not count the index files"
    [ "$(wc -l < "$counts")" = "$n" ] || die "counted $(wc -l < "$counts") index files, expected $n"
    awk -F'\t' '$3 != 11 { printf "%s: %d lines are neither a filing nor the preamble\n", $1, $3 - 11; bad = 1 } END { exit bad }' "$counts" \
        || die "the index has lines the loader does not understand"

    staging="$(create_staging sec_edgar_filings)"
    now="$(date -u +%s)"
    qid="sec_edgar-filings-$now"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(sec_index_select "$src/*.gz")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the filing index insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "staged $rows filings but the insert reports $staged"
    [ "$rows" = "$(awk -F'\t' '{ s += $2 } END { print s }' "$counts")" ] || die "staged $rows filings, the files hold $(awk -F'\t' '{ s += $2 } END { print s }' "$counts")"
    # 27,466,231 on 2026-11-28, and the index only grows.
    [ "$rows" -ge "${SEC_INDEX_MIN_ROWS:-27000000}" ] || die "only $rows filings staged; refusing to replace the table"
    replace_from_staging sec_edgar_filings "$staging"

    while IFS=$'\t' read -r q rows _; do
        f="$src/$q.gz"
        printf '%s\t%s\t%s\t%s\t%s\n' "$q" "$(md5sum < "$f" | cut -d' ' -f1)" "$(stat -c %s "$f")" "$rows" "$(date -u -d "@$now" '+%F %T')"
    done < "$counts" > "$WORK_DIR/index-ledger.tsv"
    ch --query "INSERT INTO \`$DB\`.sec_edgar_index_files (quarter, etag, bytes, rows, loaded_at) FORMAT TabSeparated" \
        < "$WORK_DIR/index-ledger.tsv"
    log "filing index: $(printf "%'d" "$(awk -F'\t' '{ s += $2 } END { print s }' "$counts")") filings from $n quarters"
}

################################################################################
# The company register (submissions.zip)
################################################################################

# The zip holds a million small JSON files, and how they are read decides whether this takes
# two minutes or half an hour. ClickHouse can read inside an archive (file('x.zip :: *.json')),
# but it reads the entries one after another on one thread: over twenty minutes for the company
# fields on 2026-11-28, and it had not finished. Unpacking to disk is worse - a million files
# to create. sec_zip_lines streams the 4.9 GB of per-CIK files out of the zip in under a minute,
# one file per line, and LineAsString on stdin splits that in parallel: 31 seconds and 650 MB for
# the whole register, measured 2026-11-28 on a busy machine.
#
# LineAsString, not JSONAsString, and one file per line, not `unzip -p`. Both of the obvious
# combinations failed the same way, with an 8 GiB allocation against the memory limit: unzip
# concatenates the files with nothing between them, and JSONAsString's reader, given that
# stream or even the newline-separated one, at some point took the rest of the input for one
# object. No file of the million contains a newline, so splitting at newlines cannot cut one.
#
# Each file is parsed once, into a named Tuple, rather than once per field: a large filer's
# file is megabytes of filing arrays, and forty extractions would parse it forty times.
#
# sec_companies_select reads stdin: one row per CIK??????????.json. The overflow files
# (CIK##########-submissions-NNN.json) hold older filings only and no company fields.
# sec_zip_lines <zip> <regex> - every member whose name matches, one per line (each is a single
# line of JSON already; a trailing newline is dropped so there is exactly one).
sec_zip_lines() {
    python3 -I -c '
import re, sys, zipfile
pat = re.compile(sys.argv[2])
out = sys.stdout.buffer
with zipfile.ZipFile(sys.argv[1]) as z:
    for i in z.infolist():
        if pat.fullmatch(i.filename):
            out.write(z.read(i).rstrip(b"\r\n"))
            out.write(b"\n")
' "$1" "$2"
}

SEC_JSON_ADDRESS='Tuple(street1 Nullable(String), street2 Nullable(String), city Nullable(String), stateOrCountry Nullable(String), zipCode Nullable(String), stateOrCountryDescription Nullable(String), isForeignLocation Nullable(UInt8), country Nullable(String))'
sec_companies_select() {
    cat <<SQL
SELECT
    toUInt32OrZero(ifNull(j.cik, '')) AS cik,
    ifNull(j.name, '') AS name,
    ifNull(j.entityType, '') AS entity_type,
    ifNull(j.sic, '') AS sic,
    ifNull(j.sicDescription, '') AS sic_description,
    ifNull(j.ownerOrg, '') AS owner_org,
    ifNull(j.insiderTransactionForOwnerExists, 0) = 1 AS insider_transactions_as_owner,
    ifNull(j.insiderTransactionForIssuerExists, 0) = 1 AS insider_transactions_as_issuer,
    arrayMap(x -> ifNull(x, ''), j.tickers) AS tickers,
    arrayMap(x -> ifNull(x, ''), j.exchanges) AS exchanges,
    ifNull(j.ein, '') AS ein,
    ifNull(j.lei, '') AS lei,
    ifNull(j.description, '') AS description,
    ifNull(j.website, '') AS website,
    ifNull(j.investorWebsite, '') AS investor_website,
    ifNull(j.category, '') AS category,
    ifNull(j.fiscalYearEnd, '') AS fiscal_year_end,
    ifNull(j.stateOfIncorporation, '') AS state_of_incorporation,
    ifNull(j.stateOfIncorporationDescription, '') AS state_of_incorporation_description,
    ifNull(ba.street1, '') AS business_street1, ifNull(ba.street2, '') AS business_street2,
    ifNull(ba.city, '') AS business_city, ifNull(ba.stateOrCountry, '') AS business_state_or_country,
    ifNull(ba.zipCode, '') AS business_zipcode, ifNull(ba.stateOrCountryDescription, '') AS business_state_or_country_description,
    ifNull(ba.isForeignLocation, 0) = 1 AS business_is_foreign, ifNull(ba.country, '') AS business_country,
    ifNull(ma.street1, '') AS mailing_street1, ifNull(ma.street2, '') AS mailing_street2,
    ifNull(ma.city, '') AS mailing_city, ifNull(ma.stateOrCountry, '') AS mailing_state_or_country,
    ifNull(ma.zipCode, '') AS mailing_zipcode, ifNull(ma.stateOrCountryDescription, '') AS mailing_state_or_country_description,
    ifNull(ma.isForeignLocation, 0) = 1 AS mailing_is_foreign, ifNull(ma.country, '') AS mailing_country,
    ifNull(j.phone, '') AS phone,
    ifNull(j.flags, '') AS flags,
    arrayMap(x -> (ifNull(x.1, ''),
                   if(ifNull(toYear(parseDateTime64BestEffortOrNull(x.2, 3)), 0) BETWEEN 1900 AND 2299, toDate32(parseDateTime64BestEffortOrNull(x.2, 3)), NULL),
                   if(ifNull(toYear(parseDateTime64BestEffortOrNull(x.3, 3)), 0) BETWEEN 1900 AND 2299, toDate32(parseDateTime64BestEffortOrNull(x.3, 3)), NULL)),
             j.formerNames)::Array(Tuple(name String, from Nullable(Date32), to Nullable(Date32))) AS former_names,
    length(j.filings.recent.filingDate) + arraySum(x -> x.filingCount, j.filings.files) AS filings,
    toDate32OrNull(arrayMax(j.filings.recent.filingDate)) AS last_filed
FROM
(
    SELECT
        JSONExtract(json, 'Tuple(
            cik Nullable(String), name Nullable(String), entityType Nullable(String), sic Nullable(String), sicDescription Nullable(String),
            ownerOrg Nullable(String), insiderTransactionForOwnerExists Nullable(UInt8), insiderTransactionForIssuerExists Nullable(UInt8),
            tickers Array(Nullable(String)), exchanges Array(Nullable(String)), ein Nullable(String), lei Nullable(String),
            description Nullable(String), website Nullable(String), investorWebsite Nullable(String), category Nullable(String),
            fiscalYearEnd Nullable(String), stateOfIncorporation Nullable(String), stateOfIncorporationDescription Nullable(String),
            addresses Tuple(mailing $SEC_JSON_ADDRESS, business $SEC_JSON_ADDRESS),
            phone Nullable(String), flags Nullable(String),
            formerNames Array(Tuple(name Nullable(String), from Nullable(String), to Nullable(String))),
            filings Tuple(recent Tuple(filingDate Array(String)), files Array(Tuple(filingCount UInt64))))') AS j,
        j.addresses.business AS ba,
        j.addresses.mailing AS ma
    FROM table
)
SQL
}

# Every filing of every filer, with what the quarterly index leaves out: the acceptance time to
# the second, the period it reports on, the 8-K item numbers, the primary document, the size and
# the XBRL flags. The CIK file holds the newest thousand or so filings under filings.recent; an
# active filer's older ones are in CIK##########-submissions-NNN.json, whose arrays are at the
# top level and which name the CIK only in the file name. Both are read, each parsed once.
#
# The arrays are parallel, one element per filing, and ARRAY JOIN needs them equal in length; a
# field an older overflow file does not carry would come back as an empty array and fail the
# whole build, so each is resized to the accession list - absent becomes empty, never a
# misalignment.
#
# sec_details_select recent   - stdin, the per-CIK files (see sec_companies_select for why)
# sec_details_select <zip>    - the 5,439 overflow files, read inside the zip: few enough that
#                               reading them one by one takes seconds, and they need their file
#                               name, which is the only place they give their CIK
SEC_JSON_FILINGS='Tuple(accessionNumber Array(String), filingDate Array(String), reportDate Array(String), acceptanceDateTime Array(String), act Array(String), form Array(String), core_type Array(String), fileNumber Array(String), filmNumber Array(String), items Array(String), size Array(UInt64), isXBRL Array(UInt8), isInlineXBRL Array(UInt8), primaryDocument Array(String), primaryDocDescription Array(String))'
sec_details_select() {
    cat <<SQL
SELECT
    cik,
    accession_number,
    toDate32OrNull(filing_date_s) AS filing_date,
    if(ifNull(toYear(parseDateTime64InJodaSyntaxOrNull(report_date_s, 'yyyy-MM-dd')), 0) BETWEEN 1900 AND 2299,
       toDate32(parseDateTime64InJodaSyntaxOrNull(report_date_s, 'yyyy-MM-dd')), NULL) AS report_date,
    parseDateTime64BestEffortOrNull(acceptance_s, 0, 'UTC') AS acceptance_time,
    act,
    form,
    core_type,
    file_number,
    film_number,
    arrayFilter(x -> x != '', splitByChar(',', items_s)) AS items,
    size,
    is_xbrl_n = 1 AS is_xbrl,
    is_inline_xbrl_n = 1 AS is_inline_xbrl,
    primary_document,
    primary_doc_description
FROM
(
$(if [ "$1" = recent ]; then cat <<IN
    SELECT
        toUInt32OrZero(JSONExtractString(json, 'cik')) AS cik,
        JSONExtract(json, 'filings', 'recent', '$SEC_JSON_FILINGS') AS f,
        length(f.accessionNumber) AS n
    FROM table
IN
else cat <<IN
    SELECT
        toUInt32OrZero(extract(_file, '^CIK([0-9]{10})-submissions-')) AS cik,
        JSONExtract(json, '$SEC_JSON_FILINGS') AS f,
        length(f.accessionNumber) AS n
    FROM file('$1 :: CIK??????????-submissions-*.json', JSONAsString)
IN
fi)
)
ARRAY JOIN
    f.accessionNumber AS accession_number,
    arrayResize(f.filingDate, n, '') AS filing_date_s,
    arrayResize(f.reportDate, n, '') AS report_date_s,
    arrayResize(f.acceptanceDateTime, n, '') AS acceptance_s,
    arrayResize(f.act, n, '') AS act,
    arrayResize(f.form, n, '') AS form,
    arrayResize(f.core_type, n, '') AS core_type,
    arrayResize(f.fileNumber, n, '') AS file_number,
    arrayResize(f.filmNumber, n, '') AS film_number,
    arrayResize(f.items, n, '') AS items_s,
    arrayResize(f.size, n, 0) AS size,
    arrayResize(f.isXBRL, n, 0) AS is_xbrl_n,
    arrayResize(f.isInlineXBRL, n, 0) AS is_inline_xbrl_n,
    arrayResize(f.primaryDocument, n, '') AS primary_document,
    arrayResize(f.primaryDocDescription, n, '') AS primary_doc_description
SQL
}

################################################################################
# The quarterly data sets: insider (Forms 3, 4, 5), 13f (Form 13F), formd (Form D)
################################################################################

# Column specs, one per table; see sec_columns for the notation. Column names are the SEC's,
# lower-cased, with underscores where the SEC ran words together.

SEC_SPEC_INSIDER_SUBMISSION='
accession_number        t
filing_date             D
period_of_report        d
date_of_orig_sub        d
no_securities_owned     b
not_subject_sec16       b
form3_holdings_reported b
form4_trans_reported    b
document_type           lc
issuer_cik              cik  ISSUERCIK
issuer_name             s    ISSUERNAME
issuer_trading_symbol   t    ISSUERTRADINGSYMBOL
remarks                 s
aff10b5one              b    AFF10B5ONE?
'
SEC_SPEC_INSIDER_OWNER='
accession_number        t
owner_cik               cik  RPTOWNERCIK
owner_name              s    RPTOWNERNAME
relationship            lc   RPTOWNER_RELATIONSHIP
title                   s    RPTOWNER_TITLE
other_text              s    RPTOWNER_TXT
street1                 s    RPTOWNER_STREET1
street2                 s    RPTOWNER_STREET2
city                    s    RPTOWNER_CITY
state                   lc   RPTOWNER_STATE
zipcode                 t    RPTOWNER_ZIPCODE
state_description       lc   RPTOWNER_STATE_DESC
file_number             t
'
# The columns every transaction and holding table shares, after its own key.
SEC_SPEC_INSIDER_OWNERSHIP='
shares_owned_following      n  SHRS_OWND_FOLWNG_TRANS
shares_owned_following_fn   s  SHRS_OWND_FOLWNG_TRANS_FN
value_owned_following       n  VALU_OWND_FOLWNG_TRANS
value_owned_following_fn    s  VALU_OWND_FOLWNG_TRANS_FN
direct_indirect_ownership   lc
direct_indirect_ownership_fn s
nature_of_ownership         s
nature_of_ownership_fn      s
'
SEC_SPEC_INSIDER_TRANS='
security_title              s
security_title_fn           s
trans_date                  d
trans_date_fn               s
deemed_execution_date       d
deemed_execution_date_fn    s
trans_form_type             lc
trans_code                  lc
equity_swap_involved        b
equity_swap_involved_fn     s  EQUITY_SWAP_TRANS_CD_FN|EQUITY_SWAP_INVOLVED_FN
trans_timeliness            lc
trans_timeliness_fn         s
trans_shares                n
trans_shares_fn             s
trans_price_per_share       n  TRANS_PRICEPERSHARE
trans_price_per_share_fn    s  TRANS_PRICEPERSHARE_FN
trans_acquired_disposed     lc TRANS_ACQUIRED_DISP_CD
trans_acquired_disposed_fn  s  TRANS_ACQUIRED_DISP_CD_FN
'
SEC_SPEC_INSIDER_DERIV='
conv_exercise_price         n
conv_exercise_price_fn      s
exercise_date               d  EXCERCISE_DATE|EXERCISE_DATE
exercise_date_fn            s  EXCERCISE_DATE_FN|EXERCISE_DATE_FN
expiration_date             d
expiration_date_fn          s
underlying_security_title   s  UNDLYNG_SEC_TITLE
underlying_security_title_fn s UNDLYNG_SEC_TITLE_FN
underlying_shares           n  UNDLYNG_SEC_SHARES
underlying_shares_fn        s  UNDLYNG_SEC_SHARES_FN
underlying_value            n  UNDLYNG_SEC_VALUE
underlying_value_fn         s  UNDLYNG_SEC_VALUE_FN
'
SEC_SPEC_INSIDER_NONDERIV_TRANS="
accession_number            t
nonderiv_trans_sk           u64
$SEC_SPEC_INSIDER_TRANS
$SEC_SPEC_INSIDER_OWNERSHIP"
SEC_SPEC_INSIDER_DERIV_TRANS="
accession_number            t
deriv_trans_sk              u64
$SEC_SPEC_INSIDER_TRANS
trans_total_value           n
trans_total_value_fn        s
$SEC_SPEC_INSIDER_DERIV
$SEC_SPEC_INSIDER_OWNERSHIP"
SEC_SPEC_INSIDER_NONDERIV_HOLDING="
accession_number            t
nonderiv_holding_sk         u64
security_title              s
security_title_fn           s
trans_form_type             lc
trans_form_type_fn          s
$SEC_SPEC_INSIDER_OWNERSHIP"
SEC_SPEC_INSIDER_DERIV_HOLDING="
accession_number            t
deriv_holding_sk            u64
security_title              s
security_title_fn           s
trans_form_type             lc
trans_form_type_fn          s
$SEC_SPEC_INSIDER_DERIV
$SEC_SPEC_INSIDER_OWNERSHIP"
SEC_SPEC_INSIDER_FOOTNOTE='
accession_number            t
footnote_id                 t
footnote_text               s  FOOTNOTE_TXT
'
SEC_SPEC_INSIDER_SIGNATURE='
accession_number            t
signature_name              s  OWNERSIGNATURENAME
signature_date              d  OWNERSIGNATUREDATE
'
# The issuer and the form a transaction belongs to, carried onto every transaction and holding
# row so that "this company's insiders" needs no join.
SEC_SPEC_INSIDER_CONTEXT='
accession_number            t
filing_date                 D
document_type               lc
issuer_cik                  cik  ISSUERCIK
issuer_trading_symbol       t    ISSUERTRADINGSYMBOL
'

SEC_SPEC_13F_SUBMISSION='
accession_number            t
filing_date                 D
submission_type             lc  SUBMISSIONTYPE
cik                         cik
period_of_report            d   PERIODOFREPORT
'
SEC_SPEC_13F_COVERPAGE='
accession_number            t
report_calendar_or_quarter  d   REPORTCALENDARORQUARTER
is_amendment                b   ISAMENDMENT
amendment_no                i   AMENDMENTNO
amendment_type              lc  AMENDMENTTYPE
conf_denied_expired         b   CONFDENIEDEXPIRED
date_denied_expired         d   DATEDENIEDEXPIRED
date_reported               d   DATEREPORTED
reason_for_non_confidentiality s REASONFORNONCONFIDENTIALITY
filing_manager_name         s   FILINGMANAGER_NAME
filing_manager_street1      s   FILINGMANAGER_STREET1
filing_manager_street2      s   FILINGMANAGER_STREET2
filing_manager_city         s   FILINGMANAGER_CITY
filing_manager_state_or_country lc FILINGMANAGER_STATEORCOUNTRY
filing_manager_zipcode      t   FILINGMANAGER_ZIPCODE
report_type                 lc  REPORTTYPE
form13f_file_number         t   FORM13FFILENUMBER
crd_number                  t   CRDNUMBER
sec_file_number             t   SECFILENUMBER
provide_info_for_instruction5 b PROVIDEINFOFORINSTRUCTION5
additional_information      s   ADDITIONALINFORMATION
'
SEC_SPEC_13F_OTHERMANAGER='
accession_number            t
other_manager_sk            u64 OTHERMANAGER_SK
cik                         cik
form13f_file_number         t   FORM13FFILENUMBER
crd_number                  t   CRDNUMBER
sec_file_number             t   SECFILENUMBER
name                        s
'
SEC_SPEC_13F_OTHERMANAGER2='
accession_number            t
sequence_number             i   SEQUENCENUMBER
cik                         cik
form13f_file_number         t   FORM13FFILENUMBER
crd_number                  t   CRDNUMBER
sec_file_number             t   SECFILENUMBER
name                        s
'
SEC_SPEC_13F_SIGNATURE='
accession_number            t
name                        s
title                       s
phone                       t
signature                   s
city                        s
state_or_country            lc  STATEORCOUNTRY
signature_date              d   SIGNATUREDATE
'
SEC_SPEC_13F_SUMMARYPAGE='
accession_number            t
other_included_managers_count i OTHERINCLUDEDMANAGERSCOUNT
table_entry_total           i   TABLEENTRYTOTAL
table_value_total           i   TABLEVALUETOTAL
is_confidential_omitted     b   ISCONFIDENTIALOMITTED
'
SEC_SPEC_13F_INFOTABLE='
accession_number            t
infotable_sk                u64
name_of_issuer              s   NAMEOFISSUER
title_of_class              s   TITLEOFCLASS
cusip                       t
figi                        t   FIGI?
value                       i
shares_or_principal         i   SSHPRNAMT
shares_or_principal_type    lc  SSHPRNAMTTYPE
put_call                    lc  PUTCALL
investment_discretion       lc  INVESTMENTDISCRETION
other_manager               t   OTHERMANAGER
voting_auth_sole            i
voting_auth_shared          i
voting_auth_none            i
'
SEC_SPEC_13F_CONTEXT='
accession_number            t
filing_date                 D
submission_type             lc  SUBMISSIONTYPE
cik                         cik
period_of_report            d   PERIODOFREPORT
'

SEC_SPEC_FORMD_SUBMISSION='
accession_number            t   ACCESSIONNUMBER
file_num                    t
filing_date                 D
sic_code                    t
schema_version              lc  SCHEMAVERSION
submission_type             lc  SUBMISSIONTYPE
test_or_live                lc  TESTORLIVE
over100_persons_flag        b   OVER100PERSONSFLAG
over100_issuer_flag         b   OVER100ISSUERFLAG
'
SEC_SPEC_FORMD_ISSUER='
accession_number            t   ACCESSIONNUMBER
is_primary_issuer           b   IS_PRIMARYISSUER_FLAG
issuer_seq_key              i
cik                         cik
entity_name                 s   ENTITYNAME
street1                     s
street2                     s
city                        s
state_or_country            lc  STATEORCOUNTRY
state_or_country_description lc STATEORCOUNTRYDESCRIPTION
zipcode                     t
phone                       t   ISSUERPHONENUMBER
jurisdiction_of_inc         lc  JURISDICTIONOFINC
issuer_previous_name_1      s   ISSUER_PREVIOUSNAME_1
issuer_previous_name_2      s   ISSUER_PREVIOUSNAME_2
issuer_previous_name_3      s   ISSUER_PREVIOUSNAME_3
edgar_previous_name_1       s   EDGAR_PREVIOUSNAME_1
edgar_previous_name_2       s   EDGAR_PREVIOUSNAME_2
edgar_previous_name_3       s   EDGAR_PREVIOUSNAME_3
entity_type                 lc  ENTITYTYPE
entity_type_other_desc      s   ENTITYTYPEOTHERDESC
year_of_inc_timespan_choice lc  YEAROFINC_TIMESPAN_CHOICE
year_of_inc_value_entered   t   YEAROFINC_VALUE_ENTERED
'
SEC_SPEC_FORMD_OFFERING='
accession_number            t   ACCESSIONNUMBER
industry_group_type         lc  INDUSTRYGROUPTYPE
investment_fund_type        lc  INVESTMENTFUNDTYPE
is_40_act                   b   IS40ACT
revenue_range               lc  REVENUERANGE
aggregate_net_asset_value_range lc AGGREGATENETASSETVALUERANGE
federal_exemptions_items_list s FEDERALEXEMPTIONS_ITEMS_LIST
is_amendment                b   ISAMENDMENT
previous_accession_number   t   PREVIOUSACCESSIONNUMBER
sale_date                   iso SALE_DATE
yet_to_occur                b   YETTOOCCUR
more_than_one_year          b   MORETHANONEYEAR
is_equity_type              b   ISEQUITYTYPE
is_debt_type                b   ISDEBTTYPE
is_option_to_acquire_type   b   ISOPTIONTOACQUIRETYPE
is_security_to_be_acquired_type b ISSECURITYTOBEACQUIREDTYPE
is_pooled_investment_fund_type b ISPOOLEDINVESTMENTFUNDTYPE
is_tenant_in_common_type    b   ISTENANTINCOMMONTYPE
is_mineral_property_type    b   ISMINERALPROPERTYTYPE
is_other_type               b   ISOTHERTYPE
description_of_other_type   s   DESCRIPTIONOFOTHERTYPE
is_business_combination_trans b ISBUSINESSCOMBINATIONTRANS
bus_comb_clarification_of_resp s BUSCOMBCLARIFICATIONOFRESP
minimum_investment_accepted n   MINIMUMINVESTMENTACCEPTED
over100_recipient_flag      b   OVER100RECIPIENTFLAG
total_offering_amount       n   TOTALOFFERINGAMOUNT
total_offering_amount_raw   t   TOTALOFFERINGAMOUNT
total_amount_sold           n   TOTALAMOUNTSOLD
total_remaining             n   TOTALREMAINING
total_remaining_raw         t   TOTALREMAINING
sales_amt_clarification_of_resp s SALESAMTCLARIFICATIONOFRESP
has_non_accredited_investors b  HASNONACCREDITEDINVESTORS
number_non_accredited_investors i NUMBERNONACCREDITEDINVESTORS
total_number_already_invested i TOTALNUMBERALREADYINVESTED
sales_comm_dollar_amount    n   SALESCOMM_DOLLARAMOUNT
sales_comm_is_estimate      b   SALESCOMM_ISESTIMATE
finders_fee_dollar_amount   n   FINDERSFEE_DOLLARAMOUNT
finders_fee_is_estimate     b   FINDERSFEE_ISESTIMATE
finder_fee_clarification_of_resp s FINDERFEECLARIFICATIONOFRESP
gross_proceeds_used_dollar_amount n GROSSPROCEEDSUSED_DOLLARAMOUNT
gross_proceeds_used_is_estimate b GROSSPROCEEDSUSED_ISESTIMATE
gross_proceeds_used_clar_of_resp s GROSSPROCEEDSUSED_CLAROFRESP
authorized_representative   b   AUTHORIZEDREPRESENTATIVE
'
SEC_SPEC_FORMD_RECIPIENT='
accession_number            t   ACCESSIONNUMBER
recipient_seq_key           i
recipient_name              s   RECIPIENTNAME
recipient_crd_number        t   RECIPIENTCRDNUMBER
associated_bd_name          s   ASSOCIATEDBDNAME
associated_bd_crd_number    t   ASSOCIATEDBDCRDNUMBER
street1                     s
street2                     s
city                        s
state_or_country            lc  STATEORCOUNTRY
state_or_country_description lc STATEORCOUNTRYDESCRIPTION
zipcode                     t
states_or_value_list        s
descriptions_list           s
foreign_solicitation        b   FOREIGNSOLICITATION
'
SEC_SPEC_FORMD_RELATEDPERSON='
accession_number            t   ACCESSIONNUMBER
related_person_seq_key      i   RELATEDPERSON_SEQ_KEY
first_name                  s   FIRSTNAME
middle_name                 s   MIDDLENAME
last_name                   s   LASTNAME
street1                     s
street2                     s
city                        s
state_or_country            lc  STATEORCOUNTRY
state_or_country_description lc STATEORCOUNTRYDESCRIPTION
zipcode                     t
relationship_1              lc
relationship_2              lc
relationship_3              lc
relationship_clarification  s   RELATIONSHIPCLARIFICATION
'
SEC_SPEC_FORMD_SIGNATURE='
accession_number            t   ACCESSIONNUMBER
signature_seq_key           i
issuer_name                 s   ISSUERNAME
signature_name              s   SIGNATURENAME
name_of_signer              s   NAMEOFSIGNER
signature_title             s   SIGNATURETITLE
signature_date              iso SIGNATUREDATE
'

# sec_family_tables <family> -> "<table> <file in the zip> <spec variable> <context spec variable or ->"
# The context is the family's SUBMISSION.tsv, joined on the accession number to carry the filing
# date, the form and the filer onto every row of the big tables. A file marked ? may be absent:
# the Form D zip of 2008q2 - one filing - has no RECIPIENTS.tsv, and its ledger row says 0 of 0.
sec_family_tables() {
    case "$1" in
        insider) cat <<'T'
sec_edgar_insider_submissions       SUBMISSION.tsv       SEC_SPEC_INSIDER_SUBMISSION       -
sec_edgar_insider_owners            REPORTINGOWNER.tsv   SEC_SPEC_INSIDER_OWNER            -
sec_edgar_insider_nonderiv_trans    NONDERIV_TRANS.tsv   SEC_SPEC_INSIDER_NONDERIV_TRANS   SEC_SPEC_INSIDER_CONTEXT
sec_edgar_insider_deriv_trans       DERIV_TRANS.tsv      SEC_SPEC_INSIDER_DERIV_TRANS      SEC_SPEC_INSIDER_CONTEXT
sec_edgar_insider_nonderiv_holdings NONDERIV_HOLDING.tsv SEC_SPEC_INSIDER_NONDERIV_HOLDING SEC_SPEC_INSIDER_CONTEXT
sec_edgar_insider_deriv_holdings    DERIV_HOLDING.tsv    SEC_SPEC_INSIDER_DERIV_HOLDING    SEC_SPEC_INSIDER_CONTEXT
sec_edgar_insider_footnotes         FOOTNOTES.tsv        SEC_SPEC_INSIDER_FOOTNOTE         -
sec_edgar_insider_signatures        OWNER_SIGNATURE.tsv  SEC_SPEC_INSIDER_SIGNATURE        -
T
        ;;
        13f) cat <<'T'
sec_edgar_13f_submissions           SUBMISSION.tsv       SEC_SPEC_13F_SUBMISSION           -
sec_edgar_13f_coverpages            COVERPAGE.tsv        SEC_SPEC_13F_COVERPAGE            -
sec_edgar_13f_other_managers        OTHERMANAGER.tsv     SEC_SPEC_13F_OTHERMANAGER         -
sec_edgar_13f_other_managers2       OTHERMANAGER2.tsv    SEC_SPEC_13F_OTHERMANAGER2        -
sec_edgar_13f_signatures            SIGNATURE.tsv        SEC_SPEC_13F_SIGNATURE            -
sec_edgar_13f_summary_pages         SUMMARYPAGE.tsv      SEC_SPEC_13F_SUMMARYPAGE          -
sec_edgar_13f_holdings              INFOTABLE.tsv        SEC_SPEC_13F_INFOTABLE            SEC_SPEC_13F_CONTEXT
T
        ;;
        formd) cat <<'T'
sec_edgar_formd_submissions         FORMDSUBMISSION.tsv  SEC_SPEC_FORMD_SUBMISSION         -
sec_edgar_formd_issuers             ISSUERS.tsv          SEC_SPEC_FORMD_ISSUER             -
sec_edgar_formd_offerings           OFFERING.tsv         SEC_SPEC_FORMD_OFFERING           -
sec_edgar_formd_recipients          RECIPIENTS.tsv?      SEC_SPEC_FORMD_RECIPIENT          -
sec_edgar_formd_related_persons     RELATEDPERSONS.tsv   SEC_SPEC_FORMD_RELATEDPERSON      -
sec_edgar_formd_signatures          SIGNATURES.tsv       SEC_SPEC_FORMD_SIGNATURE          -
T
        ;;
        *) die "unknown family $1" ;;
    esac
}

SEC_FAMILIES="insider 13f formd"

# sec_family_page <family> - the SEC page that lists the family's zips. The page is the catalogue:
# the SEC publishes no machine-readable index of these files, and two generations of path
# (/files/structureddata/... and /files/datastandardsinnovation/...) sit side by side on it, so
# the URLs are taken from it rather than built.
sec_family_page() {
    case "$1" in
        insider) echo "$SEC_WWW/data-research/sec-markets-data/insider-transactions-data-sets" ;;
        13f)     echo "$SEC_WWW/data-research/sec-markets-data/form-13f-data-sets" ;;
        formd)   echo "$SEC_WWW/data-research/sec-markets-data/form-d-data-sets" ;;
    esac
}

# The fewest zips each page has listed (2026-11-28: 83, 54 and 75). Fewer means the page changed
# shape or came back truncated, and an empty or short listing would otherwise read as "all loaded".
sec_family_min_units() {
    case "$1" in insider) echo 80 ;; 13f) echo 50 ;; formd) echo 70 ;; esac
}

# sec_units <family> -> "<unit>\t<url>" per zip, sorted. The unit is the file name less its
# family suffix: 2026q1 for 2026q1_form345.zip, 2008q2 for 2008q2_d_0.zip, and for 13F since 2024
# the filing window, 01jun2026-31aug2026.
sec_units() {
    local family="$1" page="$WORK_DIR/page-$1.html" n
    sec_curl "$(sec_family_page "$family")" "$page" -L || die "$family: could not read the listing page"
    grep -oE 'href="[^"]+\.zip"' "$page" | sed -E 's/^href="//; s/"$//' | sort -u | awk -v fam="$family" -v www="$SEC_WWW" '
        {
            url = ($0 ~ /^https?:/) ? $0 : www $0
            f = url; sub(/.*\//, "", f)
            u = f
            if (fam == "insider" && sub(/_form345\.zip$/, "", u)) {}
            else if (fam == "13f" && sub(/_form13f\.zip$/, "", u)) {}
            else if (fam == "formd" && sub(/_d(_0)?\.zip$/, "", u)) {}
            else next
            print u "\t" url
        }' | sort > "$WORK_DIR/units-$family.tsv"
    n="$(wc -l < "$WORK_DIR/units-$family.tsv")"
    [ "$n" -ge "$(sec_family_min_units "$family")" ] \
        || die "$family: the listing page has $n zips, expected at least $(sec_family_min_units "$family")"
    [ "$(cut -f1 "$WORK_DIR/units-$family.tsv" | sort | uniq -d | wc -l)" = 0 ] \
        || die "$family: two zips on the listing page map to the same unit: $(cut -f1 "$WORK_DIR/units-$family.tsv" | sort | uniq -d | head -3 | tr '\n' ' ')"
    cat "$WORK_DIR/units-$family.tsv"
}

sec_units_loaded() {
    ch_query "SELECT DISTINCT unit FROM \`$DB\`.sec_edgar_units WHERE family = '$1' ORDER BY unit"
}

# sec_find <dir> <name> - the one file of that name anywhere in the unpacked zip. Form D nests its
# files in a directory named after the quarter; the others do not.
sec_find() {
    local hits
    hits="$(find "$1" -type f -name "$2")"
    [ -n "$hits" ] && [ "$(wc -l <<<"$hits")" = 1 ] || return 1
    echo "$hits"
}

# sec_unit_select <unit> <file> <spec> <context spec or -> <context file> -> the SELECT
sec_unit_select() {
    local unit="$1" file="$2" spec="$3" ctx="$4" cfile="$5" cols ccols acc out=() c
    cols="$(sec_columns "$file" "${!spec}")" || return 1
    if [ "$ctx" = - ]; then
        cat <<SQL
SELECT '$unit' AS unit,
$cols
FROM file('$file', CustomSeparatedWithNames, '$(sec_structure "$file")')
SQL
        return 0
    fi
    ccols="$(sec_columns "$cfile" "${!ctx}" ctx_ partial)" || return 1
    acc="$(sec_position "$file" ACCESSION_NUMBER)"
    [ -n "$acc" ] || { warn "$(basename "$file") has no ACCESSION_NUMBER"; return 1; }
    for c in $(awk '!/^[[:space:]]*(#|$)/ && $1 != "accession_number" { print $1 }' <<<"${!ctx}"); do
        out+=("s.ctx_$c AS $c")
    done
    # 13F market values are whole dollars from 2023-01-03 and thousands of dollars before it; the
    # SEC's readme says so, and the column is published as filed. value_usd is the same figure in
    # dollars throughout, decided by the filing date.
    if [ "$spec" = SEC_SPEC_13F_INFOTABLE ]; then
        local v; v="toInt64OrNull(trimBoth(c$(sec_position "$file" VALUE)))"
        out+=("if(s.ctx_filing_date < toDate32('2023-01-03'), $v * 1000, $v) AS value_usd")
    fi
    cat <<SQL
SELECT '$unit' AS unit,
$cols,
$(printf '%s,\n' "${out[@]}" | sed '$ s/,$//')
FROM file('$file', CustomSeparatedWithNames, '$(sec_structure "$file")') AS l
LEFT ANY JOIN
(
    SELECT
$ccols
    FROM file('$cfile', CustomSeparatedWithNames, '$(sec_structure "$cfile")')
) AS s ON trimBoth(l.c$acc) = s.ctx_accession_number
SQL
}

# sec_unit_qid <unit> <table> - the query id of that unit's insert into that table. A function of
# the two and nothing else, so a later run can find - and drop - what an interrupted one left.
sec_unit_qid() { printf 'sec_edgar-%s-%s' "${2#sec_edgar_}" "$1" | tr -c 'A-Za-z0-9_-' '_'; }

# sec_undo_unit <family> <unit> - drops whatever parts this unit's inserts created
sec_undo_unit() {
    local family="$1" unit="$2" t _
    while read -r t _; do
        drop_parts_of "$t" "$(sec_unit_qid "$unit" "$t")"
    done < <(sec_family_tables "$family")
}

# sec_load_unit <family> <unit> <url>
#
# One zip: fetched, unpacked, every header checked against its spec, one insert per table, one
# ledger insert for the lot. A unit is all its tables or none of them: an insider quarter with its
# transactions but not its submissions has transactions nobody can attribute.
#
# The ledger is written last, so the question is what a crash before it leaves behind. Each
# insert has a query id that depends only on the unit and the table; the first thing a retry
# does is drop the parts those ids created, and the second is to count the unit's rows in every
# table, which must then be zero. drop_parts_of loses to a merge that has already folded those
# parts into bigger ones, and the count is what notices: the unit stops with an error naming the
# table rather than loading on top of itself.
sec_load_unit() {
    local family="$1" unit="$2" url="$3" zip dir bytes t file spec ctx f cfile sel qid src got
    local ledger=()
    sec_blocked && return 1
    zip="$WORK_DIR/units/$family-$unit.zip"; dir="$WORK_DIR/units/$family-$unit"
    mkdir -p "$WORK_DIR/units"
    rm -rf "$dir" "$zip"
    case "$(sec_curl "$url" "$zip"; echo $?)" in
        0) ;;
        1) warn "$family $unit: listed but not found at $url"; return 1 ;;
        *) warn "$family $unit: download failed"; return 1 ;;
    esac
    bytes="$(stat -c %s "$zip")"
    mkdir -p "$dir"
    unzip -q -o "$zip" -d "$dir" || { warn "$family $unit: could not unpack"; rm -rf "$dir" "$zip"; return 1; }
    rm -f "$zip"

    # Every file present and every header understood - the joined submission table's too -
    # before anything is inserted.
    cfile="$(sec_find "$dir" SUBMISSION.tsv || true)"
    while read -r t file spec ctx; do
        if [[ "$file" == *\? ]]; then
            sec_find "$dir" "${file%\?}" >/dev/null || continue
            file="${file%\?}"
        fi
        f="$(sec_find "$dir" "$file")" || { warn "$family $unit: no single $file in the zip"; rm -rf "$dir"; return 1; }
        sec_unit_select "$unit" "$f" "$spec" "$ctx" "$cfile" >/dev/null || { warn "$family $unit: $file is not what the loader reads"; rm -rf "$dir"; return 1; }
    done < <(sec_family_tables "$family")

    sec_undo_unit "$family" "$unit"
    while read -r t _; do
        got="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE unit = '$unit'")" || { rm -rf "$dir"; return 1; }
        [ "$got" = 0 ] || die "$family $unit: $t already holds $got rows of this unit and the ledger has none - an interrupted load whose parts have since merged. Remove them (DELETE FROM $t WHERE unit = '$unit' is not available on this disk; rebuild $t without them) before loading it again"
    done < <(sec_family_tables "$family")

    while read -r t file spec ctx; do
        if [[ "$file" == *\? ]]; then
            file="${file%\?}"
            if ! sec_find "$dir" "$file" >/dev/null; then
                ledger+=("$(printf '%s\t%s\t%s\t%s\t0\t0\t%s\t%s' "$family" "$unit" "$t" "(absent)" "$bytes" "$url")")
                continue
            fi
        fi
        f="$(sec_find "$dir" "$file")"
        sel="$(sec_unit_select "$unit" "$f" "$spec" "$ctx" "$cfile")" || { sec_undo_unit "$family" "$unit"; rm -rf "$dir"; return 1; }
        src="$(sec_source_rows "$f")"
        qid="$(sec_unit_qid "$unit" "$t")"
        if [ "$src" -gt 0 ]; then
            if ! INSERT_QUERY_ID="$qid" ch_insert_local "$t" "$sel" "${SEC_FMT[@]}" --max_memory_usage 8000000000; then
                warn "$family $unit: the insert into $t failed; undoing the unit"
                sec_undo_unit "$family" "$unit"; rm -rf "$dir"; return 1
            fi
            got="$(inserted_rows "$qid")"
        else
            got=0
        fi
        if [ "$got" != "$src" ]; then
            warn "$family $unit: $t loaded $got of $src rows; undoing the unit"
            sec_undo_unit "$family" "$unit"; rm -rf "$dir"; return 1
        fi
        ledger+=("$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s' "$family" "$unit" "$t" "$file" "$src" "$got" "$bytes" "$url")")
    done < <(sec_family_tables "$family")
    rm -rf "$dir"

    printf '%s\n' "${ledger[@]}" | ch --query "
        INSERT INTO \`$DB\`.sec_edgar_units (family, unit, table, file, source_rows, loaded_rows, zip_bytes, url)
        FORMAT TabSeparated" || { sec_undo_unit "$family" "$unit"; die "$family $unit: the ledger insert failed after the data loaded; undone"; }
    log "$family $unit: $(printf '%s\n' "${ledger[@]}" | awk -F'\t' '{ s += $6 } END { printf "%\047d", s }') rows in ${#ledger[@]} tables"
}

# sec_load_family <family> - every listed zip the ledger does not have
sec_load_family() {
    local family="$1" todo
    todo="$WORK_DIR/todo-$family.tsv"
    sec_units "$family" > "$WORK_DIR/listed-$family.tsv"
    sec_units_loaded "$family" > "$WORK_DIR/loaded-$family.txt" || die "$family: could not read the ledger"
    awk -F'\t' -v loaded="$WORK_DIR/loaded-$family.txt" '
        FILENAME == loaded { have[$1] = 1; next }
        !($1 in have)' "$WORK_DIR/loaded-$family.txt" "$WORK_DIR/listed-$family.tsv" > "$todo"
    if [ -n "${SEC_ONLY:-}" ]; then
        awk -F'\t' -v only="$SEC_ONLY" '$1 == only' "$todo" > "$todo.only"; mv "$todo.only" "$todo"
    fi
    if [ ! -s "$todo" ]; then
        log "$family: nothing to load (${SEC_ONLY:+$SEC_ONLY of }$(wc -l < "$WORK_DIR/listed-$family.tsv") listed zips)"
        return 0
    fi
    log "$family: $(wc -l < "$todo") of $(wc -l < "$WORK_DIR/listed-$family.tsv") zips to load, $SEC_JOBS at a time"
    # Each unit in its own process, so that a die in one (a merged leftover, a block) is that
    # unit's failure; the block marker is what stops the rest.
    DATASETS_NO_LOCK=1 xargs -P "$SEC_JOBS" -L 1 "$DATASET_DIR/populate/run.sh" --unit "$family" < <(cut -f1,2 "$todo" | tr '\t' ' ') || true
    sec_blocked && die "the SEC refused requests during the run ($(cat "$STATE_DIR/sec-blocked")); stopping. Remove the marker and run again later"
    sec_units_loaded "$family" > "$WORK_DIR/loaded-$family.txt"
    local missing
    missing="$(awk -F'\t' -v loaded="$WORK_DIR/loaded-$family.txt" 'FILENAME == loaded { have[$1] = 1; next } !($1 in have)' \
                   "$WORK_DIR/loaded-$family.txt" "$todo" | wc -l)"
    [ "$missing" = 0 ] || die "$family: $missing zip(s) failed to load; see the warnings above"
}

################################################################################
# Runs
################################################################################

# sec_start_run - a marker is about one run: a block ten minutes ago says nothing about now.
sec_start_run() { rm -f "$STATE_DIR/sec-blocked"; }

# sec_companies_run [force] - when submissions.zip has a new ETag, rebuild the company register
# and the filing details from it. Both are whole-table replacements through staging tables.
#
# The zip is 1.6 GB and rebuilt by the SEC every night around 04:20 UTC; see
# sec_companies_select for how it is read.
#
# The filing count is held to the register's own: every CIK file says how many filings it has
# (its recent list plus the filingCount of each overflow file), and sec_edgar_companies.filings
# is that sum. Not exactly, though: on 2026-11-28 the arrays held 27,464,693 filings and the
# declared counts summed to 27,464,691 - an overflow file's filingCount is a little stale here
# and there. A whole overflow file missing would be hundreds or thousands; the bound is 0.01%.
#
# Held filer by filer and in one direction. In December 2026 some forty filers, a block of ids
# around 2075600 among them, had overflow files of up to 38,525 filings that their CIK file did
# not count, 209 thousand in all. They are in the zip, so they are loaded; comparing the two
# sums refused the whole table from 12-12 on. What a broken read does is lose filings or take
# them twice, and those are the two things checked.
#
# CIK 0 is the SEC's own placeholder filers, 9999999990 ("SHO Aggregrated Reports") and 9999999996
# ("FORM ID ENTITY"): their ids do not fit UInt32, and toUInt32OrZero makes both 0. So the
# register has two rows with cik 0, and is summed by cik before it is compared.
sec_companies_run() {
    local force="${1:-0}" url="$SEC_WWW/Archives/edgar/daily-index/bulkdata/submissions.zip"
    local zip="$WORK_DIR/submissions.zip" etag staging qid staged rows docs now
    etag="$(sec_head_retry "$url")" || die "submissions.zip: no answer to HEAD (last HTTP status $(cat "$WORK_DIR/last-http-code" 2>/dev/null || echo '?'))"
    # zip.loaded is written once both tables are in. zip.etag only says what was downloaded: going
    # by it, a run that swapped in the register and then refused the filing details was never
    # finished, and the details stayed at 2026-12-04 for a month.
    if [ "$(cat "$zip.loaded" 2>/dev/null)" = "$etag" ] && [ "$force" != 1 ] \
       && [ "$(ch_query "SELECT count() FROM \`$DB\`.sec_edgar_companies")" != 0 ]; then
        log "submissions.zip: unchanged"
        return 0
    fi
    if ! { [ -s "$zip" ] && [ "$(cat "$zip.etag" 2>/dev/null)" = "$etag" ]; }; then
        log "submissions.zip: fetching"
        rm -f "$zip" "$zip.etag"
        sec_curl "$url" "$zip.part" || die "submissions.zip: download failed"
        # The ETag of a multipart upload is not an MD5 of the body; the zip's own CRCs are the check.
        unzip -tqq "$zip.part" >/dev/null || die "submissions.zip: the archive is damaged"
        mv "$zip.part" "$zip"
        echo "$etag" > "$zip.etag"
    fi
    # One file per filer is the count everything below is held to.
    docs="$(unzip -Z1 "$zip" | grep -cE '^CIK[0-9]{10}\.json$')"
    [ "$docs" -ge "${SEC_MIN_COMPANIES:-950000}" ] || die "submissions.zip holds only $docs filer files"
    now="$(date -u +%s)"

    staging="$(create_staging sec_edgar_companies)"
    qid="sec_edgar-companies-$now"
    sec_zip_lines "$zip" 'CIK[0-9]{10}\.json' \
        | INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(sec_companies_select)" \
              --input-format LineAsString --structure 'json String' --max_memory_usage 8000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the company register insert failed"; }
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] && [ "$rows" = "$docs" ] \
        || die "company register: $docs filer files, $staged inserted, $rows staged"
    replace_from_staging sec_edgar_companies "$staging"
    log "company register: $(printf "%'d" "$rows") filers"

    staging="$(create_staging sec_edgar_filing_details)"
    qid="sec_edgar-details-$now"
    sec_zip_lines "$zip" 'CIK[0-9]{10}\.json' \
        | INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(sec_details_select recent)" \
              --input-format LineAsString --structure 'json String' --max_memory_usage 8000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the filing details insert failed"; }
    staged="$(inserted_rows "$qid")"
    INSERT_QUERY_ID="$qid-overflow" ch_insert_local "$staging" "$(sec_details_select "$zip")" --max_memory_usage 8000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staging\`"; die "the older filing details insert failed"; }
    staged=$((staged + $(inserted_rows "$qid-overflow")))
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "filing details: $staged inserted, $rows staged"
    local declared
    declared="$(ch_query "SELECT sum(filings) FROM \`$DB\`.sec_edgar_companies")"
    local short twice
    read -r short twice < <(ch_query "
        SELECT sum(if(c.filings > d.n, c.filings - d.n, 0)), sum(d.n - d.u)
        FROM (SELECT cik, sum(filings) AS filings FROM \`$DB\`.sec_edgar_companies GROUP BY cik) AS c
        LEFT JOIN (SELECT cik, count() AS n, uniqExact(accession_number) AS u
                   FROM \`$DB\`.\`$staging\` GROUP BY cik) AS d ON c.cik = d.cik")
    [[ "$short" =~ ^[0-9]+$ && "$twice" =~ ^[0-9]+$ ]] || die "filing details: could not compare them with the register"
    [ "$((short * 10000))" -le "$declared" ] \
        || die "filing details: $short of the $declared filings the filers' own files declare are missing"
    [ "$((twice * 10000))" -le "$declared" ] || die "filing details: $twice filings are staged twice"
    [ "$rows" = "$declared" ] || log "filing details: $rows staged, the filers' own files declare $declared (within bounds)"
    # 27,464,699 on 2026-11-28; it only grows.
    [ "$rows" -ge "${SEC_DETAILS_MIN_ROWS:-27000000}" ] || die "only $rows filing details staged; refusing to replace the table"
    replace_from_staging sec_edgar_filing_details "$staging"
    log "filing details: $(printf "%'d" "$rows") filings"
    echo "$etag" > "$zip.loaded"
}
