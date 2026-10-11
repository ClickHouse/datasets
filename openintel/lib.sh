# OpenINTEL: daily active DNS measurements of a large part of the global namespace, published openly
# by the University of Twente, SIDN, NLnet Labs and SURF. About 25 TB of it, and growing by ~10 GB a
# day.
#
# Everything comes from S3-compatible object storage at object.openintel.nl, anonymously and without
# credentials, so ClickHouse reads it directly with s3(...NOSIGN...) and nothing is staged on disk.
# Four buckets: openintel-public (the forward DNS measurements, 24.5 TB), rir-data (registry-level
# reverse DNS and WHOIS), openintel-ptl (the prefix and AS top lists), and seeseetld (the ccTLD name
# lists, which is the one bucket that does not allow anonymous listing - that one is enumerated
# through OpenINTEL's own HTML index instead).
#
# Their terms ask that downloads not put undue load on the project's servers, and note that the data
# only changes once a day. OPENINTEL_JOBS is therefore small by default: three months of one
# measurement at a time, not thirty.

OI_HOST="https://object.openintel.nl"
OI_INDEX="https://openintel.nl/download"
# Their download index is behind a click-through of the terms, which sets exactly this cookie. The
# terms are in LICENSE-openintel.txt, shipped with this dataset as clause 1 requires.
OI_COOKIE="openintel-data-agreement-accepted=true"

# oi_inventory <bucket> -> path to a cached "key<TAB>size" listing, one line per object
# S3 ListObjectsV2, anonymous, paginated. Cached for a day: the listing of openintel-public alone is
# 184,000 objects and it only changes when a new day is published.
oi_inventory() {
    local bucket="$1" f="$STATE_DIR/inv-$1.tsv"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 86400 ]; then echo "$f"; return 0; fi
    log "listing $bucket" >&2
    python3 - "$OI_HOST/$bucket" "$f.tmp" <<'PY' || return 1
import re, sys, urllib.parse, urllib.request
base, out = sys.argv[1], sys.argv[2]
tok = None
with open(out, "w") as o:
    while True:
        q = {"list-type": "2", "max-keys": "1000"}
        if tok: q["continuation-token"] = tok
        x = urllib.request.urlopen(base + "?" + urllib.parse.urlencode(q), timeout=180).read().decode()
        for m in re.finditer(r"<Key>(.*?)</Key>.*?<Size>(\d+)</Size>", x, re.S):
            o.write(f"{m.group(1)}\t{m.group(2)}\n")
        t = re.search(r"<NextContinuationToken>(.*?)</NextContinuationToken>", x)
        if not t or "<IsTruncated>false</IsTruncated>" in x: break
        tok = t.group(1)
PY
    mv "$f.tmp" "$f"
    echo "$f"
}

# oi_cctld_index -> path to a cached "key<TAB>size" listing for the seeseetld bucket
# That bucket answers GETs but not listings, so the index is crawled from the HTML directory pages -
# a few thousand requests, done once and cached for a week.
oi_cctld_index() {
    local f="$STATE_DIR/inv-seeseetld.tsv"
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 604800 ]; then echo "$f"; return 0; fi
    log "crawling the ccTLD list index" >&2
    python3 - "$OI_INDEX" "$OI_COOKIE" "$f.tmp" <<'PY' || return 1
import html, re, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
index, cookie, out = sys.argv[1], sys.argv[2], sys.argv[3]
def page(path):
    for _ in range(3):
        try:
            req = urllib.request.Request(index + path, headers={"Cookie": cookie, "User-Agent": "curl/8"})
            return urllib.request.urlopen(req, timeout=120).read().decode("utf-8", "replace")
        except Exception:
            pass
    return ""
def entries(path, prefix):
    # The directory links wrap an <img>, so the name is taken from the href rather than the text.
    return [n for n in re.findall(r'href="/download[^"]*/([^/"]+)"', page(path)) if n.startswith(prefix)]
def files(path):
    t = page(path)
    rows = []
    for m in re.finditer(r'<tr[^>]*>(.*?)</tr>', t, re.S):
        cells = re.findall(r'<td[^>]*>(.*?)</td>', m.group(1), re.S)
        if len(cells) < 2: continue
        href = re.search(r'href="(https://object\.openintel\.nl/[^"]+)"', cells[0])
        size = html.unescape(re.sub(r'<[^>]+>', '', cells[1])).strip()
        if not href: continue
        m2 = re.match(r'([\d.]+)\s*([KMGT]?B)', size)
        b = int(float(m2.group(1)) * {"B":1,"KB":1e3,"MB":1e6,"GB":1e9,"TB":1e12}[m2.group(2)]) if m2 else 0
        rows.append((href.group(1), b))
    return rows
base = "/domain-lists/cctlds"
tlds = entries(base, "tld=")
def months_of(tld):
    got = []
    for y in entries(f"{base}/{tld}", "year="):
        for m in entries(f"{base}/{tld}/{y}", "month="):
            got.append(f"{base}/{tld}/{y}/{m}")
    return got
with ThreadPoolExecutor(8) as ex:
    months = [m for r in ex.map(months_of, tlds) for m in r]
def days_of(mp):
    return [f"{mp}/{d}" for d in entries(mp, "day=")]
with ThreadPoolExecutor(8) as ex:
    days = [d for r in ex.map(days_of, months) for d in r]
with ThreadPoolExecutor(8) as ex, open(out, "w") as o:
    for rows in ex.map(files, days):
        for url, b in rows:
            o.write(f"{url}\t{b}\n")
PY
    mv "$f.tmp" "$f"
    echo "$f"
}

# oi_fdns_structure -> the structure to read the Parquet with, derived from the table itself
# The measurement's schema grew from 70 columns in 2016 to 100 now, so the read is pinned to the
# table's own column list and input_format_parquet_allow_missing_columns fills in what a file
# predates. Without it every era would need its own SELECT.
oi_fdns_structure() {
    local f="$STATE_DIR/fdns-structure.txt"
    [ -s "$f" ] || ch_query "
        SELECT arrayStringConcat(groupArray(concat(name, ' ', t)), ', ') FROM (
            SELECT name, multiIf(name = 'timestamp', 'Nullable(Int64)',
                                 type = 'LowCardinality(String)', 'Nullable(String)',
                                 concat('Nullable(', type, ')')) AS t
            FROM system.columns
            WHERE database = '$DB' AND table = 'openintel_fdns'
              AND name NOT IN ('basis', 'source', 'list_country', 'date')
            ORDER BY position)" > "$f"
    cat "$f"
}

# How an insert is shaped. The default block of a million rows turns one month of .se into dozens of
# parts, and three months load at once: merges on this disk cannot keep up with that, and the loader
# spent a night failing every unit with "Too many parts (3090 with average size of 18.37 MiB)".
# Blocks of twenty million rows or a gigabyte make parts that merges can live with.
OI_INSERT_SHAPE=(--max_insert_threads 2 --min_insert_block_size_rows 20000000
                 --min_insert_block_size_bytes 1000000000)

# oi_insert <table> <query id> "<SELECT>" [settings...] -> prints the number of rows written
# The row count comes from query_log rather than from counting the table: several months load at
# once, and they land in the same table.
oi_insert() {
    local table="$1" qid="$2" select="$3"; shift 3
    # An insert that dies halfway has still committed the blocks it got through, and there is no
    # partition to drop them with, so they are dropped by name.
    #
    # "Too many parts" is the exception: it says the table is behind on merges, not that the unit is
    # bad, and failing the unit for it means failing every unit for as long as the backlog lasts.
    # Wait for the merges and try again.
    local attempt out
    for attempt in 1 2 3 4 5; do
        out="$(ch --query_id "$qid" "$@" --query "INSERT INTO \`$DB\`.\`$table\` $select" 2>&1)" && break
        drop_parts_of "$table" "$qid"
        case "$out" in
            *TOO_MANY_PARTS*)
                log "$table is behind on merges; waiting $((attempt * 120))s before retrying"
                sleep $((attempt * 120)) ;;
            *) printf '%s\n' "$out" >&2; return 1 ;;
        esac
        [ "$attempt" -lt 5 ] || { printf '%s\n' "$out" >&2; return 1; }
    done
    # query_log is flushed on a timer, and under load that timer is not the seconds this used to
    # wait: the counts came back empty and the manifest recorded zero rows for months that held
    # millions. Flush it, then look.
    local rows="" i
    for i in 1 2 3 4 5 6; do
        ch_query "SYSTEM FLUSH LOGS query_log" >/dev/null 2>&1 || true
        rows="$(ch_query "SELECT written_rows FROM system.query_log WHERE query_id = '$qid' AND type = 'QueryFinish' LIMIT 1" 2>/dev/null)"
        [ -z "$rows" ] || break
        sleep 5
    done
    [ -n "$rows" ] || warn "$table: could not read the row count of $qid from query_log"
    echo "${rows:-0}"
}

# oi_record <unit> <dataset> <source> <objects> <bytes> <rows>
oi_record() {
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "$4" "$5" "$6" "$(date -u +%s)" \
        | ch --query "INSERT INTO \`$DB\`.openintel_loads FORMAT TSV"
}

# oi_load_fdns <source> <year> <month>
# One month of one measurement: a glob over that month's days, straight from the bucket into the
# table. CrUX has a country level above the year, hence the two shapes.
oi_load_fdns() {
    local src="$1" y="$2" m="$3"
    local basis glob unit inv objects bytes rows qid
    case "$src" in
        alexa|crux|majestic|radar|tranco|umbrella) basis=toplist ;;
        *) basis=zonefile ;;
    esac
    unit="openintel-public/fdns/basis=$basis/source=$src/year=$y/month=$m"
    if [ "$src" = crux ]; then
        glob="$OI_HOST/openintel-public/fdns/basis=$basis/source=$src/country-code=*/year=$y/month=$m/day=*/*.parquet"
    else
        glob="$OI_HOST/openintel-public/fdns/basis=$basis/source=$src/year=$y/month=$m/day=*/*.parquet"
    fi
    inv="$(oi_inventory openintel-public)" || return 1
    read -r objects bytes < <(awk -F'\t' -v p="fdns/basis=$basis/source=$src/" -v y="year=$y/" -v m="month=$m/" \
        'index($1, p) == 1 && index($1, y) && index($1, m) {n++; b += $2} END {print n+0, b+0}' "$inv")
    [ "$objects" -gt 0 ] || { warn "$unit: no objects"; return 1; }
    qid="oi-fdns-$src-$y$m-$$"
    rows="$(oi_insert openintel_fdns "$qid" "
        SELECT
            '$basis' AS basis, '$src' AS source,
            extract(_path, 'country-code=([a-z0-9-]+)') AS list_country,
            toDate(concat(extract(_path, 'year=(\d+)'), '-', extract(_path, 'month=(\d+)'), '-', extract(_path, 'day=(\d+)'))) AS date,
            * REPLACE (toDateTime64(timestamp / 1000, 3) AS timestamp)
        FROM s3('$glob', NOSIGN, Parquet, '$(oi_fdns_structure)')" \
        --input_format_parquet_allow_missing_columns 1 --input_format_null_as_default 1 \
        "${OI_INSERT_SHAPE[@]}" --max_download_threads 4 --s3_max_connections 32)" || return 1
    oi_record "$unit" fdns "$src" "$objects" "$bytes" "$rows"
    log "$unit: $rows rows from $objects objects"
}

# oi_load_fdns_day <source> <year-month> <day>
# The month in progress, a day at a time. No partition to drop - the other days of the month live in
# the same one - so a day whose insert dies halfway can leave rows behind. The wholesale reload when
# the month completes is what cleans that up, and the monitor compares the tables against
# openintel_loads in the meantime, so it shows.
oi_load_fdns_day() {
    local src="$1" ym="$2" d="$3" y="${2%%-*}" m="${2##*-}"
    local basis glob unit inv objects bytes rows qid
    case "$src" in
        alexa|crux|majestic|radar|tranco|umbrella) basis=toplist ;;
        *) basis=zonefile ;;
    esac
    unit="openintel-public/fdns/basis=$basis/source=$src/year=$y/month=$m/day=$d"
    if [ "$src" = crux ]; then
        glob="$OI_HOST/openintel-public/fdns/basis=$basis/source=$src/country-code=*/year=$y/month=$m/day=$d/*.parquet"
    else
        glob="$OI_HOST/openintel-public/fdns/basis=$basis/source=$src/year=$y/month=$m/day=$d/*.parquet"
    fi
    inv="$(oi_inventory openintel-public)" || return 1
    read -r objects bytes < <(awk -F'\t' -v p="fdns/basis=$basis/source=$src/" -v s="year=$y/month=$m/day=$d/" \
        'index($1, p) == 1 && index($1, s) {n++; b += $2} END {print n+0, b+0}' "$inv")
    [ "$objects" -gt 0 ] || { warn "$unit: no objects"; return 1; }
    qid="oi-fdns-$src-$y$m$d-$$"
    rows="$(oi_insert openintel_fdns "$qid" "
        SELECT
            '$basis' AS basis, '$src' AS source,
            extract(_path, 'country-code=([a-z0-9-]+)') AS list_country,
            toDate('$y-$m-$d') AS date,
            * REPLACE (toDateTime64(timestamp / 1000, 3) AS timestamp)
        FROM s3('$glob', NOSIGN, Parquet, '$(oi_fdns_structure)')" \
        --input_format_parquet_allow_missing_columns 1 --input_format_null_as_default 1 \
        "${OI_INSERT_SHAPE[@]}" --max_download_threads 4 --s3_max_connections 32)" || return 1
    oi_record "$unit" fdns "$src" "$objects" "$bytes" "$rows"
    log "$unit: $rows rows from $objects objects"
}

# oi_load_rir <rdns|whois> <year> <month>
# JSONL, one object per line - except in the reverse DNS files, where a line is sometimes an array of
# them, so every line is unwrapped before it is parsed.
oi_load_rir() {
    local kind="$1" y="$2" m="$3" dir table unit glob inv objects bytes rows qid sel
    case "$kind" in
        rdns)  dir=rirs-rdns-formatted; table=openintel_rir_rdns ;;
        whois) dir=whois-formatted;     table=openintel_rir_whois ;;
        *) die "oi_load_rir: unknown kind $kind" ;;
    esac
    unit="rir-data/$dir/type=enriched/year=$y/month=$m"
    glob="$OI_HOST/$unit/day=*/hour=*/*.jsonl.bz2"
    inv="$(oi_inventory rir-data)" || return 1
    read -r objects bytes < <(awk -F'\t' -v p="$dir/type=enriched/year=$y/month=$m/" \
        'index($1, p) == 1 {n++; b += $2} END {print n+0, b+0}' "$inv")
    [ "$objects" -gt 0 ] || { warn "$unit: no objects"; return 1; }
    if [ "$kind" = rdns ]; then
        sel="
        WITH raw AS (
            SELECT
                toDate(concat(extract(_path, 'year=(\d+)'), '-', extract(_path, 'month=(\d+)'), '-', extract(_path, 'day=(\d+)'))) AS date,
                arrayJoin(if(startsWith(trimLeft(line), '['), JSONExtractArrayRaw(line), [line])) AS o
            FROM s3('$glob', NOSIGN, LineAsString))
        SELECT
            date,
            toDateTime(JSONExtractInt(o, 'timestamp')) AS time,
            JSONExtractString(o, 'source') AS rir,
            toUInt8(JSONExtractInt(o, 'af')) AS af,
            JSONExtractString(o, 'start_address') AS start_address,
            JSONExtractString(o, 'end_address') AS end_address,
            JSONExtract(o, 'prefixes', 'Array(String)') AS prefixes,
            JSONExtractBool(o, 'host_bit') AS host_bit,
            JSONExtractBool(o, 'adjusted') AS adjusted,
            JSONExtractBool(o, 'rfc_2317') AS rfc_2317,
            JSONExtract(o, 'rdns', 'name', 'Array(String)') AS rdns_name,
            JSONExtract(o, 'rdns', 'origin', 'Array(String)') AS rdns_origin,
            JSONExtractInt(o, 'rdns', 'ttl') AS rdns_ttl,
            JSONExtractString(o, 'rdns', 'rdclass') AS rdns_class,
            JSONExtractKeys(o, 'rdns', 'rdatasets') AS record_types,
            arrayMap(k -> JSONExtract(JSONExtractRaw(o, 'rdns', 'rdatasets'), k, 'Array(String)'), record_types) AS records
        FROM raw"
    else
        sel="
        WITH raw AS (
            SELECT
                toDate(concat(extract(_path, 'year=(\d+)'), '-', extract(_path, 'month=(\d+)'), '-', extract(_path, 'day=(\d+)'))) AS date,
                arrayJoin(if(startsWith(trimLeft(line), '['), JSONExtractArrayRaw(line), [line])) AS o
            FROM s3('$glob', NOSIGN, LineAsString))
        SELECT
            date,
            toDateTime(JSONExtractInt(o, 'timestamp')) AS time,
            JSONExtractString(o, 'source') AS rir,
            JSONExtractInt(o, 'serial') AS serial,
            toUInt8(JSONExtractInt(o, 'af')) AS af,
            JSONExtractString(o, 'start_address') AS start_address,
            JSONExtractString(o, 'end_address') AS end_address,
            JSONExtract(o, 'prefixes', 'Array(String)') AS prefixes,
            JSONExtractString(o, 'netname') AS netname,
            JSONExtractString(o, 'descr') AS descr,
            JSONExtractString(o, 'country') AS country,
            JSONExtractString(o, 'status') AS status,
            JSONExtractString(o, 'mnt-by') AS maintainer,
            toDateTime(JSONExtractInt(o, 'created')) AS created,
            toDateTime(JSONExtractInt(o, 'last-modified')) AS last_modified,
            JSONExtractBool(o, 'use_route') AS use_route
        FROM raw"
    fi
    qid="oi-rir-$kind-$y$m-$$"
    rows="$(oi_insert "$table" "$qid" "$sel" "${OI_INSERT_SHAPE[@]}" --max_download_threads 4)" || return 1
    oi_record "$unit" "rir_$kind" "$kind" "$objects" "$bytes" "$rows"
    log "$unit: $rows rows from $objects objects"
}

# oi_ptl_object <inventory> <dir/week> <basename without extension>
# Resolves which of the two forms OpenINTEL actually published for this week. They gzipped these
# CSVs partway through and the changeover is not clean: 24 of the 44 weeks have only
# `<name>.csv.gz`, the other 20 have both it and the plain `.csv`. Every week has the gzipped one,
# so that is the one to ask for - ClickHouse decompresses it by extension - and asking for `.csv`
# unconditionally is a 404 on more than half the history. Prints nothing if the week has neither.
oi_ptl_object() {
    local inv="$1" path="$2" name="$3" k
    for k in "$name.csv.gz" "$name.csv"; do
        if awk -F'\t' -v want="$path/$k" '$1 == want {found=1; exit} END {exit !found}' "$inv"; then
            printf '%s' "$k"; return 0
        fi
    done
    return 1
}

# oi_load_ptl <prefix|as> <week directory, e.g. 20260630_to_20260706>
# Two rankings per week, published as CSV whose list columns are one long quoted string each.
oi_load_ptl() {
    local kind="$1" week="$2" dir table unit rows qid r objects=0 bytes=0 inv
    local stem obj loaded=0
    case "$kind" in
        prefix) dir=prefix-top-lists; stem=prefix_top_list; table=openintel_prefix_top_lists ;;
        as)     dir=as-top-lists;     stem=as_top_list;     table=openintel_as_top_lists ;;
        *) die "oi_load_ptl: unknown kind $kind" ;;
    esac
    unit="openintel-ptl/$dir/$week"
    inv="$(oi_inventory openintel-ptl)" || return 1
    read -r objects bytes < <(awk -F'\t' -v p="$dir/$week/" 'index($1, p) == 1 {n++; b += $2} END {print n+0, b+0}' "$inv")
    [ "$objects" -gt 0 ] || { warn "$unit: no objects"; return 1; }
    local total=0
    for r in ranked presence; do
        qid="oi-ptl-$kind-$week-$r-$$"
        if ! obj="$(oi_ptl_object "$inv" "$dir/$week" "${stem}_${r}")"; then
            warn "$unit: no ${stem}_${r} csv published for this week, skipping"
            continue
        fi
        if [ "$kind" = prefix ]; then
            rows="$(oi_insert "$table" "$qid" "
                SELECT
                    toDate('${week:0:4}-${week:4:2}-${week:6:2}') AS week_start,
                    toDate('${week:12:4}-${week:16:2}-${week:18:2}') AS week_end,
                    '$r' AS ranking,
                    prefix, weight,
                    arrayFilter(x -> x != '', splitByRegexp(',\\s*', domains)) AS domains,
                    arrayFilter(x -> x != '', splitByRegexp(',\\s*', ips)) AS ips,
                    arrayMap(x -> toUInt32OrZero(x), arrayFilter(x -> x != '', splitByRegexp(',\\s*', ases))) AS ases
                FROM s3('$OI_HOST/$unit/$obj', NOSIGN, CSVWithNames,
                        'prefix String, weight Float64, domains String, ips String, ases String')")" || return 1
        else
            rows="$(oi_insert "$table" "$qid" "
                SELECT
                    toDate('${week:0:4}-${week:4:2}-${week:6:2}') AS week_start,
                    toDate('${week:12:4}-${week:16:2}-${week:18:2}') AS week_end,
                    '$r' AS ranking,
                    -- The ASN column is itself a list when a prefix is announced by more than one.
                    arrayMap(x -> toUInt32OrZero(x), arrayFilter(x -> x != '', splitByRegexp(',\\s*', asn))) AS asns,
                    weight,
                    arrayFilter(x -> x != '', splitByRegexp(',\\s*', prefixes)) AS prefixes,
                    arrayFilter(x -> x != '', splitByRegexp(',\\s*', domains)) AS domains,
                    arrayFilter(x -> x != '', splitByRegexp(',\\s*', ips)) AS ips
                FROM s3('$OI_HOST/$unit/$obj', NOSIGN, CSVWithNames,
                        'asn String, weight Float64, prefixes String, domains String, ips String')")" || return 1
        fi
        total=$((total + rows))
        loaded=$((loaded + 1))
    done
    # A week with neither ranking is not a loaded week; leaving it out of the ledger means a later
    # run retries it, which is what should happen if OpenINTEL publishes it late.
    [ "$loaded" -gt 0 ] || { warn "$unit: no rankings published, not recording"; return 1; }
    oi_record "$unit" "${kind}_top_lists" "$kind" "$objects" "$bytes" "$total"
    log "$unit: $total rows from $objects objects"
}

# oi_load_cctld <tld> <year> <month>
# The one bucket without anonymous listing: no glob is possible, so the exact URLs come from the
# crawled index and each day is inserted on its own. A TLD-month is a handful of files.
oi_load_cctld() {
    local tld="$1" y="$2" m="$3" unit idx objects bytes rows qid url d total=0
    unit="seeseetld/lists/tld=$tld/year=$y/month=$m"
    idx="$(oi_cctld_index)" || return 1
    read -r objects bytes < <(awk -F'\t' -v p="/lists/tld=$tld/year=$y/month=$m/" 'index($1, p) {n++; b += $2} END {print n+0, b+0}' "$idx")
    [ "$objects" -gt 0 ] || { warn "$unit: no objects"; return 1; }
    while IFS= read -r url; do
        d="$(sed -E 's|.*/day=([0-9]+)/.*|\1|' <<<"$url")"
        qid="oi-cctld-$tld-$y$m$d-$$"
        rows="$(oi_insert openintel_cctld_domains "$qid" "
            SELECT '$tld' AS tld, toDate('$y-$m-$d') AS date, domain
            FROM url('$url', CSV, 'domain String')")" || return 1
        total=$((total + rows))
    done < <(awk -F'\t' -v p="/lists/tld=$tld/year=$y/month=$m/" 'index($1, p) {print $1}' "$idx")
    oi_record "$unit" cctld "$tld" "$objects" "$bytes" "$total"
    log "$unit: $total rows from $objects objects"
}

# oi_plan -> the units that are not loaded yet, smallest first, as "<kind> <a> <b> <c>" lines
# A unit is one month of one measurement, except in the month still being written, where it is one
# day: the current month grows every night, and re-reading 60 GB of .se to pick up a single new day
# is exactly the undue load their terms ask us not to cause. Once a month is complete, the days it
# was loaded in stand for it and it is not read again.
oi_plan() {
    ch_query "SELECT unit FROM \`$DB\`.openintel_loads FINAL" > "$WORK_DIR/loaded.txt"
    python3 "$DATASET_DIR/plan.py" \
        --loaded "$WORK_DIR/loaded.txt" \
        --fdns "$(oi_inventory openintel-public)" \
        --rir "$(oi_inventory rir-data)" \
        --ptl "$(oi_inventory openintel-ptl)" \
        --cctld "$(oi_cctld_index)" \
        ${OPENINTEL_RECENT:+--recent}
}
