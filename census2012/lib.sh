# The Internet Census 2012: one scan of the whole IPv4 address space, 265 billion records, taken with
# a botnet of 420,000 devices that had no password. See the README for what that means for the data.
#
# The census is distributed as a 6 MB torrent, which is not a thing a loader can resume file by file,
# so this takes it from the Internet Archive's copy of the same 244,428 files over HTTP. The archive
# item bundles the service probes into one tar per probe (the census ships them as 243,321 separate
# files); everything else is one object per /8 block.
#
# The work is dominated by decompression. The census is packed with ZPAQ 1.10 at its highest setting -
# 609 GB down from 9.7 TB - and that unpacks at about 1.4 MB/s on one core, so the job is measured in
# core-days and CENSUS_JOBS decides how many of them run at once. Downloading is not the problem: the
# archive serves ~15 MB/s on one stream and ~46 MB/s on six.

CENSUS_ITEM="${CENSUS_ITEM:-Carna_Internet_Census}"
CENSUS_BASE="https://archive.org/download/$CENSUS_ITEM"
CENSUS_MANIFEST="internet_census_2012_filelist.tsv"

# <manifest directory>:<table>. The census's own names on the left, ours on the right.
CENSUS_BLOCK_COMPONENTS="tcpip_fp:census2012_tcpip_fingerprints syncscan:census2012_syncscan rdns:census2012_rdns hostprobes:census2012_hostprobes icmp_ping:census2012_icmp_ping"

# census_table <component>
census_table() {
    case "$1" in
        tcpip_fp) echo census2012_tcpip_fingerprints ;;
        syncscan) echo census2012_syncscan ;;
        rdns) echo census2012_rdns ;;
        hostprobes) echo census2012_hostprobes ;;
        icmp_ping) echo census2012_icmp_ping ;;
        serviceprobes) echo census2012_serviceprobes ;;
        traceroute) echo census2012_traceroute ;;
        IP_ID_Sequence) echo census2012_ip_id_sequence ;;
        *) die "unknown component: $1" ;;
    esac
}

# census_manifest_file -> the census's own list of its 244,428 files, with a sha1 and both sizes for
# each. Mirrored into raw/ because it is 30 MB and every run needs it.
census_manifest_file() {
    local f="$STATE_DIR/$CENSUS_MANIFEST"
    if [ ! -s "$f" ]; then
        fetch_raw "$CENSUS_BASE/$CENSUS_MANIFEST" "$f" "$(r2_raw_prefix "$CENSUS_MANIFEST")" >&2
    fi
    echo "$f"
}

# census_parse_select <component> <file name> [<port> <proto> <probe>]
# The SELECT that turns one decompressed log into the table's columns. The logs are read as TSVRaw:
# they are raw text, not escaped text, and TSV would eat a backslash that the census never put there.
census_parse_select() {
    local comp="$1" f="$2" port="${3:-}" proto="${4:-}" probe="${5:-}"
    case "$comp" in
    icmp_ping) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    multiIf(startsWith(c3, 'alive'), 'alive',
            c3 = 'unreachable', 'unreachable',
            startsWith(c3, 'Icmp Type:'), 'icmp_type',
            startsWith(c3, 'Icmp Error:'), 'icmp_error',
            'other') AS kind,
    toUInt32OrZero(extract(c3, '^alive(?: from [0-9.]+)?, ([0-9]+)\$')) * 10 AS rtt_us,
    toIPv4OrDefault(if(startsWith(c3, 'alive'),
        extract(c3, '^alive from ([0-9.]+),'),
        extract(c3, ', from ([0-9.]+) *\$'))) AS responder,
    toUInt8OrZero(extract(c3, '^Icmp (?:Type|Error): ([0-9]+),')) AS icmp_code,
    multiIf(startsWith(c3, 'Icmp '), extract(c3, '^Icmp (?:Type|Error): [0-9]+,(.*), from '),
            kind = 'other', c3,
            '') AS icmp_message
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String')
SQL
    ;;
    rdns) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    if(match(c3, '^\\\\([0-9]+\\\\)\$'), '', c3) AS name,
    toUInt8OrZero(extract(c3, '^\\\\(([0-9]+)\\\\)\$')) AS error
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String')
SQL
    ;;
    hostprobes) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    if(c3 IN ('up', 'down'), c3, 'unknown') AS state,
    replaceRegexpOne(c4, ' \\\\([0-9.]+s latency\\\\)\\\\.\$', '') AS reason,
    toUInt32(round(toFloat64OrZero(extract(c4, '\\\\(([0-9.]+)s latency\\\\)')) * 1000000)) AS latency_us
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String, c4 String')
SQL
    ;;
    syncscan) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    -- Nmap writes 'open|filtered'; the census wrote 'filterd' for 'filtered' in some of its runs,
    -- which is a typo rather than a state, and 111 of the 221 syncscan files carry it. Anything
    -- else unrecognised still fails the load loudly, which is how this was found.
    replaceAll(replaceAll(c3, 'filterd', 'filtered'), '|', '_') AS state,
    c4 AS reason,
    c5 AS proto,
    if(c6 = '', [], arrayMap(p -> toUInt16OrZero(p), splitByChar(',', c6))) AS ports
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String')
SQL
    ;;
    tcpip_fp) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    c3 AS fingerprint
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String')
SQL
    ;;
    IP_ID_Sequence) cat <<SQL
SELECT
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    c3 AS id_class
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String')
SQL
    ;;
    traceroute) cat <<SQL
SELECT
    toDateTime(toUInt32OrZero(c1)) AS time,
    toIPv4OrDefault(c2) AS source,
    toIPv4OrDefault(c3) AS target,
    c4 AS proto,
    c5 AS result
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String, c4 String, c5 String')
SQL
    ;;
    serviceprobes) cat <<SQL
SELECT
    toUInt16($port) AS port,
    '$proto' AS proto,
    '$probe' AS probe,
    toIPv4OrDefault(c1) AS ip,
    toDateTime(toUInt32OrZero(c2)) AS time,
    -- 1:Open 2:Open/Reset 3:Open/Timeout 4:Closed/Reset 5:Timeout. Anything else yields an empty
    -- string and the insert fails, which is what should happen if the format is not what we think.
    ['open', 'open_reset', 'open_timeout', 'closed_reset', 'timeout'][toUInt8OrZero(c3)] AS state,
    c4 AS response_qp
FROM file('$f', TSVRaw, 'c1 String, c2 String, c3 String, c4 String')
SQL
    ;;
    *) die "unknown component: $comp" ;;
    esac
}

# census_fetch <url> <dest>
# Not the shared fetch(): that one probes with a HEAD first, and the archive answers HEAD on a
# download URL with a 500, which over 244,428 files is a lot of noise for nothing.
census_fetch() {
    local url="$1" dest="$2" i
    for i in 1 2 3 4 5; do
        curl -fsSL --max-time 14400 --retry 3 --retry-delay 10 -o "$dest" "$url" 2>/dev/null && return 0
        rm -f "$dest"
        sleep $((i * 15))
    done
    warn "could not download $(basename "$dest")"
    return 1
}

# census_unpack <archive> <target dir> -> prints the path of the one file it contained
# zpaq has no way to extract to a named file or to stdout - "-to" is a directory - so it goes into an
# empty directory and whatever turns up there is the log.
census_unpack() {
    local archive="$1" dir="$2" out
    rm -rf "$dir"; mkdir -p "$dir"
    ( cd "$dir" && zpaq x "$archive" ) >/dev/null 2>&1 || { warn "zpaq failed on $(basename "$archive")"; return 1; }
    out="$(find "$dir" -type f | head -n1)"
    [ -n "$out" ] || { warn "zpaq produced nothing from $(basename "$archive")"; return 1; }
    echo "$out"
}

# census_record <manifest path> <component> <rows>
# One row per source file, written only after its records are in. This table is the loader's memory:
# a rerun asks it what is already loaded rather than keeping a state file that can disagree with the
# database.
census_record() {
    local path="$1" comp="$2" rows="$3" line
    line="$(grep -F -m1 "$(printf '%s\t' "$path")" "$(census_manifest_file)")" || line=""
    local sha1 comp_bytes raw_bytes
    sha1="$(printf '%s' "$line" | cut -f2)"
    comp_bytes="$(printf '%s' "$line" | cut -f3)"
    raw_bytes="$(printf '%s' "$line" | cut -f4)"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$path" "$comp" "$sha1" "${comp_bytes:-0}" "${raw_bytes:-0}" "$rows" "$(date -u +%s)" \
        | ch --query "INSERT INTO \`$DB\`.census2012_files FORMAT TSV"
}

# One file of icmp_ping is nine gigabytes of text and fourteen of them load at once; with the
# default block of a million rows that left 3,356 parts averaging 5.49 MiB and the inserts started
# failing with "Too many parts". Twenty million rows or a gigabyte per block gives merges a chance.
CH_INSERT_ARGS=(--max_insert_threads 2 --min_insert_block_size_rows 20000000
                --min_insert_block_size_bytes 1000000000)

# census_load_log <component> <manifest path> <raw log> [<port> <proto> <probe>]
census_load_log() {
    local comp="$1" path="$2" raw="$3" port="${4:-}" proto="${5:-}" probe="${6:-}"
    local dir base rows table
    dir="$(dirname "$raw")"; base="$(basename "$raw")"; table="$(census_table "$comp")"
    rows="$(wc -l < "$raw")"
    local qid attempt out
    # If the insert dies halfway it has still committed some blocks, and with no partition to drop
    # them with they are dropped by name - otherwise the retry would load the file twice.
    #
    # "Too many parts" is not a bad file, it is a table behind on merges, so it waits rather than
    # giving the file back to the next pass.
    for attempt in 1 2 3 4 5; do
        qid="census-$(basename "$path" .zpaq)-$$-$RANDOM"
        out="$( { cd "$dir" && INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$(census_parse_select "$comp" "$base" "$port" "$proto" "$probe")"; } 2>&1 )" && break
        drop_parts_of "$table" "$qid"
        case "$out" in
            *TOO_MANY_PARTS*)
                log "$table is behind on merges; waiting $((attempt * 120))s before retrying $path"
                sleep $((attempt * 120)) ;;
            *) warn "insert of $path failed"; printf '%s\n' "$out" | head -3 >&2; return 1 ;;
        esac
        [ "$attempt" -lt 5 ] || { warn "insert of $path failed after $attempt attempts"; return 1; }
    done
    census_record "$path" "$comp" "$rows"
    log "$path: $rows records"
}

# census_load_block <component> <block>   one /8 of one of the five block-split components
census_load_block() {
    local comp="$1" n="$2" obj="${1}_${2}.zpaq" path="/$1/$2.zpaq"
    local work="$WORK_DIR/$comp-$n" archive="$WORK_DIR/$comp-$n.zpaq" raw rc=0
    mkdir -p "$WORK_DIR"
    census_fetch "$CENSUS_BASE/$obj" "$archive" || return 1
    raw="$(census_unpack "$archive" "$work")" || { rm -rf "$archive" "$work"; return 1; }
    rm -f "$archive"
    census_load_log "$comp" "$path" "$raw" || rc=1
    rm -rf "$work"
    return $rc
}

# census_load_single <component>   traceroute and IP_ID_Sequence are one file each
census_load_single() {
    local comp="$1" obj="$1.zpaq" path="/$1.zpaq"
    local work="$WORK_DIR/$comp" archive="$WORK_DIR/$comp.zpaq" raw rc=0
    census_fetch "$CENSUS_BASE/$obj" "$archive" || return 1
    raw="$(census_unpack "$archive" "$work")" || { rm -rf "$archive" "$work"; return 1; }
    rm -f "$archive"
    # Not partitioned - there is only one file - so a retry truncates.
    ch_query "TRUNCATE TABLE \`$DB\`.\`$(census_table "$comp")\`"
    census_load_log "$comp" "$path" "$raw" || rc=1
    rm -rf "$work"
    return $rc
}

# census_load_probe <tar name>   one probe against one port, across every /8 the census has for it
census_load_probe() {
    local obj="$1" stem="${1#serviceprobes_}"; stem="${stem%.tar}"
    local port="${stem%%-*}" rest="${stem#*-}" proto probe
    proto="$(echo "${rest%%_*}" | tr 'A-Z' 'a-z')"; probe="${rest#*_}"
    local work="$WORK_DIR/sp-$stem" tar="$WORK_DIR/$obj" rc=0 member raw n path
    mkdir -p "$work"
    census_fetch "$CENSUS_BASE/$obj" "$tar" || { rm -rf "$work"; return 1; }
    tar xf "$tar" -C "$work" || { warn "tar failed on $obj"; rm -f "$tar"; rm -rf "$work"; return 1; }
    rm -f "$tar"
    # The members are the /8 blocks of this probe, small enough to unpack one at a time.
    while IFS= read -r member; do
        n="$(basename "$member" .zpaq)"; n="${n##*-}"
        path="/serviceprobes/$stem/$(basename "$member")"
        raw="$(census_unpack "$member" "$work/out")" || { rc=1; continue; }
        census_load_log serviceprobes "$path" "$raw" "$port" "$proto" "$probe" || rc=1
        rm -rf "$work/out" "$member"
    done < <(find "$work" -name '*.zpaq' | sort -V)
    rm -rf "$work"
    return $rc
}
