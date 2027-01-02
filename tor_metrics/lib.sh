# Tor Project CollecTor: the Tor network's own record of itself, every month since 2005.
# https://collector.torproject.org/archive/ - CC0 (https://metrics.torproject.org/: "Data on this
# site is freely available under a CC0 no copyright declaration").
#
# CollecTor publishes one .tar.xz per descriptor type per month. This loads three types:
#
#   relay-descriptors/consensuses        consensuses-YYYY-MM.tar.xz         2007-10 ->  4.6 GB xz
#       -> tor_consensuses (one row per hourly consensus) and tor_consensus_entries (one row per
#          relay per consensus, about 1.1 billion rows)
#   relay-descriptors/server-descriptors server-descriptors-YYYY-MM.tar.xz  2005-12 -> 53.5 GB xz
#       -> tor_server_descriptors (one row per descriptor a relay published, ~70-110 M rows)
#   exit-lists                           exit-list-YYYY-MM.tar.xz           2010-02 ->  0.8 GB xz
#       -> tor_exit_lists (one row per exit address per hourly TorDNSEL list, ~250-350 M rows)
#
# Parsing is ClickHouse SQL. Each archive is streamed - `xz -dc | python3 -I tar2tsv.py` - as one
# TSV line per member file (path, content) into clickhouse-local, which splits the descriptor
# text into lines and fields; nothing is unpacked to disk. (ClickHouse can read a .tar.xz member by
# member itself, but at ~100 us a member that is three times slower for server descriptors; see
# tar2tsv.py.) A recent consensus month is 2.6 GB of text in a 26 MB archive and parses in ~15 s.
#
# Unit of work: one archive. It is staged into tables of its own (`<table>_stage_<YYYYMM>`), the
# staged counts are checked against what the archive holds (its member count, read by Python's
# tarfile; for the server descriptors, the complete descriptors it cut; and for the entries, the
# relay count every consensus row carries), and then moved in. Two ways in:
#
#   - The target has nothing in the staged time window: append_from_staging, one compacted part,
#     atomic. This is the backfill.
#   - It has something there: INSERT ... SELECT from staging WHERE the natural key is not already
#     in the target within that window, then drop the staging table. This is the update.
#
# The second path exists because CollecTor rewrites archives. The current month's archive is
# re-issued every day with the new day appended, and last month's gets a final rewrite a few days
# into the next one. It also has to exist for server descriptors at all: a recent archive holds
# descriptors by the month they were collected, not published, so 5.5% of the 2026-10 archive
# was published in September or November and the windows of neighbouring archives
# overlap (measured: 28,043 of 511,142). An anti-join on the natural key - (fingerprint,
# valid_after), descriptor_digest, (list_time, fingerprint, exit_address) - within the staged
# window is exact (a duplicate carries the same time, so it is in the window), and it makes a
# repeated unit add nothing. So a crash between the insert and the ledger row costs a repeated
# download, never a double count.
#
# Because the windows of neighbouring server-descriptor archives overlap, two archives of one type
# must not be merged in concurrently (both could find the window empty and MOVE). Types run in
# parallel (TOR_JOBS, default 2), archives within a type one after another.
#
# The ledger (tor_archives) is keyed by archive name and the listing's Last-Modified. An archive
# is pending when that pair has no ledger row; the exact byte count comes from the download.

TOR_BASE="${TOR_BASE:-https://collector.torproject.org/archive}"
TOR_UA="${TOR_UA:-ClickHouse public datasets loader (clickhouse.com)}"
TOR_TYPES_DEFAULT="consensuses server-descriptors exit-lists"
# Insert settings: the entries table is narrow; the descriptors are wide-ish but small per month.
TOR_INSERT_SETTINGS=(--max_insert_threads 2 --min_insert_block_size_rows 2000000 --min_insert_block_size_bytes 500000000)

# tor_type_dir <type> -> directory under archive/;  tor_type_prefix <type> -> archive file prefix
tor_type_dir() {
    case "$1" in
        consensuses)        echo relay-descriptors/consensuses ;;
        server-descriptors) echo relay-descriptors/server-descriptors ;;
        exit-lists)         echo exit-lists ;;
        *) die "unknown type $1" ;;
    esac
}
tor_type_prefix() {
    case "$1" in
        consensuses)        echo consensuses ;;
        server-descriptors) echo server-descriptors ;;
        exit-lists)         echo exit-list ;;
        *) die "unknown type $1" ;;
    esac
}
# The fewest archives each listing may have. Measured 2026-11-28: 230, 251 (2006-01 was never
# collected) and 202. Every month adds one, so a shorter listing is a truncated or refused one.
tor_type_min_archives() {
    case "$1" in
        consensuses)        echo 230 ;;
        server-descriptors) echo 251 ;;
        exit-lists)         echo 202 ;;
    esac
}
# The tables an archive of each type feeds, the first one being the one whose count is checked
# against the archive's file count.
tor_type_tables() {
    case "$1" in
        consensuses)        echo "tor_consensuses tor_consensus_entries" ;;
        server-descriptors) echo "tor_server_descriptors" ;;
        exit-lists)         echo "tor_exit_lists" ;;
    esac
}

# tor_listing <type> -> "<archive>\t<last modified YYYY-MM-DD HH:MM>" per archive, oldest first.
# The Apache index of the directory. Dies when it cannot be read or is shorter than it has ever
# been: an empty work list is indistinguishable from a finished load.
tor_listing() {
    local type="$1" dir prefix out n
    dir="$(tor_type_dir "$type")"; prefix="$(tor_type_prefix "$type")"
    out="$(curl -fsS --retry 5 --retry-delay 10 --max-time 300 -A "$TOR_UA" "$TOR_BASE/$dir/")" \
        || die "$type: could not read the listing of $TOR_BASE/$dir/"
    out="$(sed -n -E "s#^.*<a href=\"($prefix-[0-9]{4}-[0-9]{2}\.tar\.xz)\">[^<]*</a> +([0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}) +.*\$#\1\t\2#p" <<<"$out" | sort)"
    n="$(grep -c . <<<"$out" || true)"
    [ "${n:-0}" -ge "$(tor_type_min_archives "$type")" ] \
        || die "$type: the listing has $n archives, fewer than the $(tor_type_min_archives "$type") it had on 2026-11-28"
    printf '%s\n' "$out"
}

# tor_month <archive name> -> YYYY-MM
tor_month() { sed -E 's/^.*-([0-9]{4}-[0-9]{2})\.tar\.xz$/\1/' <<<"$1"; }

################################################################################
# Transforms. Each prints a SELECT for clickhouse-local over one archive.
#
# Every timestamp goes through replaceRegexpOne(x, '[.][0-9]+$', '') before a strict parse: the
# spec says "YYYY-MM-DD HH:MM:SS", but one relay (ordb1, Tor 0.2.3.25) published 19 descriptors
# in 2013-07 with milliseconds ("published 2013-07-18 11:42:04.993"), which killed the first run.
# The fraction is dropped (the columns are DateTime); anything else malformed still fails.
################################################################################

# tor_consensuses_select <archive file> <month YYYY-MM> <archive name>
tor_consensuses_select() {
    cat <<SQL
SELECT
    valid_after,
    parseDateTime(replaceRegexpOne(extract(b, '\nfresh-until ([^\n]+)'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS fresh_until,
    parseDateTime(replaceRegexpOne(extract(b, '\nvalid-until ([^\n]+)'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS valid_until,
    toUInt16(extract(b, '\nconsensus-method ([0-9]+)')) AS consensus_method,
    splitByChar(' ', extract(b, '\nknown-flags ([^\n]+)')) AS known_flags,
    arrayFilter(x -> x != '', splitByChar(',', extract(b, '\nclient-versions ([^\n]*)'))) AS client_versions,
    arrayFilter(x -> x != '', splitByChar(',', extract(b, '\nserver-versions ([^\n]*)'))) AS server_versions,
    CAST((arrayMap(x -> splitByChar('=', x)[1], params_kv), arrayMap(x -> toInt64(splitByChar('=', x)[2]), params_kv)),
         'Map(String, Int64)') AS params,
    CAST((arrayMap(x -> splitByChar('=', x)[1], weights_kv), arrayMap(x -> toInt64(splitByChar('=', x)[2]), weights_kv)),
         'Map(String, Int64)') AS bandwidth_weights,
    extract(b, '\nrecommended-client-protocols ([^\n]*)') AS recommended_client_protocols,
    extract(b, '\nrecommended-relay-protocols ([^\n]*)') AS recommended_relay_protocols,
    extract(b, '\nrequired-client-protocols ([^\n]*)') AS required_client_protocols,
    extract(b, '\nrequired-relay-protocols ([^\n]*)') AS required_relay_protocols,
    extract(b, '\nshared-rand-current-value [0-9]+ ([^\n]*)') AS shared_rand_current,
    arrayFilter(x -> NOT endsWith(x, '-legacy'), extractAll(b, '\ndir-source ([^ \n]+)')) AS authorities,
    toUInt8(length(extractAll(b, '\n(directory-signature )'))) AS signatures,
    toUInt32(countSubstrings(t, '\nr ')) AS relays,
    toUInt32(countSubstrings(t, '\nw ')) AS relays_with_bandwidth,
    toUInt32(length(b)) AS bytes,
    path AS file,
    '$3' AS archive
FROM
(
    SELECT
        raw_blob AS b,
        -- The text the entries are parsed from; see tor_consensus_entries_select.
        if(position(b, '\ndirectory-footer\n') = 0 AND position(b, '\ndirectory-signature ') = 0,
           substring(b, 1, length(b) - position(reverse(b), '\n') + 1), b) AS t,
        path,
        parseDateTime(replaceRegexpOne(extract(b, '\nvalid-after ([^\n]+)'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS valid_after,
        arrayFilter(x -> x != '', splitByChar(' ', extract(b, '\nparams ([^\n]*)'))) AS params_kv,
        arrayFilter(x -> x != '', splitByChar(' ', extract(b, '\nbandwidth-weights ([^\n]*)'))) AS weights_kv
    FROM file('/dev/stdin', TabSeparated, 'path String, raw_blob String')
)
SQL
}

# tor_consensus_entries_select <archive file> <month YYYY-MM>
#
# The relays are the stretch between the first "\nr " and the footer ("directory-footer" since
# consensus method 9, "directory-signature" before it), split on "\nr ".
#
# Truncated files. CollecTor holds at least two consensuses that stop part way, with no footer
# and no signatures (tor_consensuses.signatures = 0 marks them, and they are kept):
#   - 2020-11-23 06:00: 868 KB, 2,300 relays; the text ends after a complete "w" line, so the
#     last relay has no "p" line.
#   - 2026-01-29 10:00: 61 KB; the text ends inside an "r" line, after the ORPort and without the
#     DirPort or a newline.
# The rule for both: such a file is cut back to its last complete line (the last newline), and
# the relays are what remains. A cut inside a line could leave a plausible wrong value ("w
# Bandwidth=23" from "Bandwidth=23400"), so a partial line is never parsed; an entry whose "r"
# line was the partial one disappears with it. An entry whose "r" line survived is kept even if
# later lines are missing, with those fields empty (2020-11-23's last relay has no exit policy
# summary). tor_consensuses.relays counts "\nr " in the same cut-back text, so the staged
# entries equal sum(relays) exactly. Before the footer fallback, 11 of 2020-11-23's relays were
# lost to a negative substring() length.
#
# Each entry is then its own lines: r (identity), a (more OR addresses), s (flags), v (version), pr (protocols),
# w (bandwidth), p (exit policy summary). Identity and digest are unpadded base64 in the file and
# hex here, the form every other Tor tool (and tor_server_descriptors) uses.
#
# Regexes say [^\n] rather than `.`: ClickHouse compiles them with dot matching newline, and
# '(.+)$' takes the rest of a 3 MB consensus.
tor_consensus_entries_select() {
    cat <<SQL
SELECT
    valid_after,
    upper(hex(base64Decode(r[2] || '='))) AS fingerprint,
    r[1] AS nickname,
    upper(hex(base64Decode(r[3] || '='))) AS descriptor_digest,
    parseDateTime(replaceRegexpOne(r[4] || ' ' || r[5], '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS published,
    toIPv4(r[6]) AS address,
    toUInt16(r[7]) AS or_port,
    toUInt16(r[8]) AS dir_port,
    arrayMap(l -> substring(l, 3), arrayFilter(l -> startsWith(l, 'a '), kl)) AS or_addresses,
    arrayFilter(x -> x != '', splitByChar(' ', substring(arrayFirst(l -> startsWith(l, 's '), kl), 3))) AS flags,
    substring(arrayFirst(l -> startsWith(l, 'v '), kl), 3) AS version,
    substring(arrayFirst(l -> startsWith(l, 'pr '), kl), 4) AS protocols,
    if(w_line = '', NULL, toUInt32(extract(w_line, '(?:^| )Bandwidth=([0-9]+)'))) AS bandwidth,
    position(w_line, 'Unmeasured=1') > 0 AS unmeasured,
    substring(arrayFirst(l -> startsWith(l, 'p '), kl), 3) AS exit_policy_summary
FROM
(
    SELECT
        valid_after,
        arrayJoin(arrayFilter(x -> x != '', splitByString('\nr ', body))) AS e,
        splitByChar('\n', e) AS lines,
        splitByChar(' ', lines[1]) AS r,
        -- The keyword lines, without the r line: a relay may be called "a", "s", "v", "w" or "p".
        arraySlice(lines, 2) AS kl,
        substring(arrayFirst(l -> startsWith(l, 'w '), kl), 3) AS w_line
    FROM
    (
        SELECT
            parseDateTime(replaceRegexpOne(extract(t, '\nvalid-after ([^\n]+)'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS valid_after,
            -- A truncated file (no footer, no signature) is first cut back to its last complete
            -- line, and its relays then run to the end of that text.
            if(position(raw_blob, '\ndirectory-footer\n') = 0 AND position(raw_blob, '\ndirectory-signature ') = 0,
                       substring(raw_blob, 1, length(raw_blob) - position(reverse(raw_blob), '\n') + 1), raw_blob) AS t,
            position(t, '\nr ') AS p1,
            multiIf(position(t, '\ndirectory-footer\n') > 0, position(t, '\ndirectory-footer\n'),
                    position(t, '\ndirectory-signature ') > 0, position(t, '\ndirectory-signature '),
                    length(t) + 1) AS p2,
            if(p1 = 0, '', substring(t, p1, p2 - p1)) AS body
        FROM file('/dev/stdin', TabSeparated, 'path String, raw_blob String')
    )
)
SQL
}

# tor_server_descriptors_select <archive file> <month YYYY-MM> <archive name>
#
# One row per complete descriptor. tar2tsv.py --server-descriptors does the cut: each TSV line is
# one descriptor, from its "router " line through its signature block, with CollecTor's annotations
# around it removed. A file normally holds one, but the source has three other shapes:
#   - Spliced files. 193 of 612,066 files in 2016-09 hold the head of one descriptor, cut off at
#     an arbitrary byte, with "@uploaded-at <time>" and "@source" glued on, and then a complete
#     descriptor:
#         bandwidth 10023553@uploaded-at 2016-09-15 09:05:15
#         @source "158.69.102.208"
#         router tor2goddardnetnz 158.69.102.208 443 0 80 ...
#     The file is named after the head, but the head's text is gone - no other file in the archive
#     has it - so the complete descriptor after it is the file's one row. 160 of the 193 are also
#     archived as files of their own (the digest dedup keeps one). Parsing the file whole is what
#     failed on 2016-09 ("Cannot parse string '10023553@uploaded-at' as UInt64").
#   - Concatenated files. One file in 2026-04 is 2,005,764,222 bytes of 320,881 descriptors one
#     after another: 320,861 complete (138,468 distinct, 39,208 of them in no other file) and 20
#     cut off before their signature.
#   - Truncated files. 65 more files in 2026-04 end inside their descriptor (the shortest, 88
#     bytes, is a router line and the first bytes of its certificate), so they give no row.
# Pieces without a signature block are dropped and counted, and the loader bounds them: 2016-09
# drops 193, 2026-04 drops 85. Scanned 2016-09..2026-11 on 2026-12-03 (63.4 M files): 125 more
# spliced files in 2016-10..2026-11, and the concatenated and truncated files only in 2026-04.
#
# The digest is computed, not taken from the file name: CollecTor named files by the SHA-1 digest until
# about 2019 and by the SHA-256 of the whole file since, and the consensus `r` line carries the
# SHA-1, which is over "router " through "router-signature\n". The fingerprint is computed too,
# as the SHA-1 of the DER signing key: the `fingerprint` line is optional and the oldest
# descriptors lack it. Pre-0.2 descriptors prefix some keywords with "opt ", stripped here.
tor_server_descriptors_select() {
    cat <<SQL
SELECT
    upper(hex(SHA1(substring(d, 1, position(d, '\nrouter-signature\n') + 17)))) AS descriptor_digest,
    upper(hex(SHA1(base64Decode(replaceAll(
        extract(d, '\nsigning-key\n-----BEGIN RSA PUBLIC KEY-----\n([A-Za-z0-9+/=\n]+)\n-----END RSA PUBLIC KEY-----'),
        '\n', ''))))) AS fingerprint,
    router[2] AS nickname,
    toIPv4(router[3]) AS address,
    toUInt16(router[4]) AS or_port,
    toUInt16(router[6]) AS dir_port,
    parseDateTime(replaceRegexpOne(kw('published'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS published,
    kw('platform') AS platform,
    extract(platform, '^Tor ([^ ]+)') AS tor_version,
    extract(platform, ' on (.*)\$') AS os,
    if(kw('proto') != '', kw('proto'), kw('protocols')) AS protocols,
    toUInt64OrNull(kw('uptime')) AS uptime,
    toUInt64(bw[1]) AS bandwidth_rate,
    toUInt64(bw[2]) AS bandwidth_burst,
    toUInt64(bw[3]) AS bandwidth_observed,
    splitByChar(' ', kw('extra-info-digest'))[1] AS extra_info_digest,
    arrayFilter(x -> x != '', splitByChar(' ', kw('family'))) AS family,
    kw('contact') AS contact,
    arrayFilter(l -> startsWith(l, 'accept ') OR startsWith(l, 'reject '), lines) AS exit_policy,
    kw('ipv6-policy') AS ipv6_policy,
    arrayMap(l -> substring(l, 12), arrayFilter(l -> startsWith(l, 'or-address '), lines)) AS or_addresses,
    kw('master-key-ed25519') AS master_key_ed25519,
    arrayExists(l -> l = 'hidden-service-dir' OR startsWith(l, 'hidden-service-dir '), lines) AS hidden_service_dir,
    has(lines, 'tunnelled-dir-server') AS tunnelled_dir_server,
    has(lines, 'caches-extra-info') AS caches_extra_info,
    has(lines, 'allow-single-hop-exits') AS allow_single_hop_exits,
    kw('hibernating') = '1' AS hibernating,
    parseDateTimeOrNull(replaceRegexpOne(substring(kw('overload-general'), 3), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS overload_general,
    toUInt32(length(d)) AS bytes,
    path AS file,
    '$3' AS archive
FROM
(
    SELECT
        path,
        raw_blob AS d,
        arrayMap(l -> if(startsWith(l, 'opt '), substring(l, 5), l), splitByChar('\n', d)) AS lines,
        splitByChar(' ', lines[1]) AS router,
        splitByChar(' ', kw('bandwidth')) AS bw
    FROM file('/dev/stdin', TabSeparated, 'path String, raw_blob String')
)
SQL
}

# The "kw" helper above is a SQL macro the caller substitutes: kw('x') is the rest of the first
# line that starts with "x ", or '' if there is none. ClickHouse has no user functions with a
# lambda over a column from the query, so it is expanded textually.
tor_expand_kw() {
    sed -E "s/kw\('([a-z0-9-]+)'\)/substring(arrayFirst(l -> startsWith(l, '\1 '), lines), length('\1 ') + 1)/g"
}

# tor_exit_lists_select <archive file> <month YYYY-MM> <archive name>
#
# TorDNSEL's exit lists: an hourly snapshot of every exit relay and the address its traffic was
# seen leaving from. The snapshot time is the file name; the "Downloaded" header line it repeats
# was dropped from the format in 2016. One file of 2026-07 is named "...-19-10-06-exit-list", hence
# the optional suffix; unmatched, it stopped every later month from loading. Every ExitNode has at least one ExitAddress (measured:
# 3.18 M entries, none without), and about 0.6% have more than one.
tor_exit_lists_select() {
    cat <<SQL
SELECT
    list_time,
    downloaded,
    lines[1] AS fingerprint,
    parseDateTime(replaceRegexpOne(substring(arrayFirst(l -> startsWith(l, 'Published '), lines), 11), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS published,
    parseDateTimeOrNull(replaceRegexpOne(substring(arrayFirst(l -> startsWith(l, 'LastStatus '), lines), 12), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS last_status,
    toIPv4(splitByChar(' ', addr)[2]) AS exit_address,
    parseDateTime(replaceRegexpOne(splitByChar(' ', addr)[3] || ' ' || splitByChar(' ', addr)[4], '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS exit_address_time,
    '$3' AS archive
FROM
(
    SELECT
        parseDateTime(extract(path, '([0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9]{2}-[0-9]{2})(?:-exit-list)?\$'), '%Y-%m-%d-%H-%i-%s') AS list_time,
        parseDateTimeOrNull(replaceRegexpOne(extract(raw_blob, '\nDownloaded ([^\n]+)'), '[.][0-9]+\$', ''), '%Y-%m-%d %H:%i:%s') AS downloaded,
        arrayJoin(arraySlice(splitByString('\nExitNode ', raw_blob), 2)) AS e,
        splitByChar('\n', e) AS lines,
        arrayJoin(arrayFilter(l -> startsWith(l, 'ExitAddress '), lines)) AS addr
    FROM file('/dev/stdin', TabSeparated, 'path String, raw_blob String')
)
SQL
}

# tor_tar2tsv_args <table> -> how tar2tsv.py cuts the archive for this table: one line per
# descriptor for the server descriptors, one per file otherwise.
tor_tar2tsv_args() {
    [ "$1" != tor_server_descriptors ] || echo --server-descriptors
}

# tor_select <table> <archive file> <month> <archive name> -> the transform for one table
tor_select() {
    case "$1" in
        tor_consensuses)        tor_consensuses_select "$2" "$3" "$4" ;;
        tor_consensus_entries)  tor_consensus_entries_select "$2" "$3" "$4" ;;
        tor_server_descriptors) tor_server_descriptors_select "$2" "$3" "$4" | tor_expand_kw ;;
        tor_exit_lists)         tor_exit_lists_select "$2" "$3" "$4" ;;
        *) die "no transform for $1" ;;
    esac
}

# tor_time_column <table> / tor_key <table>: the window column and the natural key the update
# path anti-joins on.
tor_time_column() {
    case "$1" in
        tor_consensuses|tor_consensus_entries) echo valid_after ;;
        tor_server_descriptors)                echo published ;;
        tor_exit_lists)                        echo list_time ;;
    esac
}
tor_key() {
    case "$1" in
        tor_consensuses)        echo "valid_after" ;;
        tor_consensus_entries)  echo "fingerprint, valid_after" ;;
        tor_server_descriptors) echo "descriptor_digest" ;;
        tor_exit_lists)         echo "list_time, fingerprint, exit_address" ;;
    esac
}

################################################################################
# Loading
################################################################################

# tor_download <url> <dest> -> fetches into <dest>, checking the byte count against the server's.
# Returns 1 on a refusal or a short read, after retries. 403/429 raise the block marker.
tor_download() {
    local url="$1" dest="$2" hdr code len got attempt=0
    hdr="$dest.headers"
    while :; do
        code="$(curl -sS -A "$TOR_UA" --max-time 7200 -D "$hdr" -o "$dest.part" -w '%{http_code}' "$url" || echo 000)"
        if [ "$code" = 200 ]; then
            len="$(sed -n -E 's/^[Cc]ontent-[Ll]ength: *([0-9]+).*/\1/p' "$hdr" | tail -n1)"
            got="$(stat -c %s "$dest.part")"
            if [ -n "$len" ] && [ "$len" = "$got" ]; then
                mv -f "$dest.part" "$dest"; rm -f "$hdr"; return 0
            fi
            log "$url: got $got of ${len:-?} bytes"
        fi
        case "$code" in
            403|429) touch "$WORK_DIR/BLOCKED"; warn "$url: HTTP $code - the source is refusing us"; rm -f "$dest.part" "$hdr"; return 1 ;;
            404) warn "$url: HTTP 404"; rm -f "$dest.part" "$hdr"; return 1 ;;
        esac
        attempt=$((attempt + 1))
        if [ "$attempt" -ge 6 ]; then rm -f "$dest.part" "$hdr"; warn "$url: HTTP $code after $attempt attempts"; return 1; fi
        sleep $((attempt * 30))
    done
}

# tor_merge <table> <staging> -> moves the staged rows into <table>; prints how many it added.
#
# A server-descriptor archive can hold one descriptor twice, as two files that differ only by a
# trailing blank line (348 of 511,142 in 2026-10), so the staging table is checked for repeated
# keys too, and the INSERT keeps one of each.
tor_merge() {
    local t="$1" s="$2" col key lo hi existing dups qid n
    col="$(tor_time_column "$t")"; key="$(tor_key "$t")"
    read -r lo hi dups < <(ch_query "SELECT toUnixTimestamp(min($col)), toUnixTimestamp(max($col)), count() - uniqExact($key)
                                     FROM \`$DB\`.\`$s\`" --format TSV)
    [ -n "$lo" ] && [ -n "$dups" ] || die "$s: could not read its time window"
    existing="$(ch_query "SELECT count() FROM \`$DB\`.\`$t\` WHERE $col BETWEEN toDateTime($lo) AND toDateTime($hi)")"
    [ -n "$existing" ] || die "$t: could not count the rows in the window of $s"
    if [ "$existing" = 0 ] && [ "$dups" = 0 ]; then
        n="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
        append_from_staging "$t" "$s" >&2
        echo "$n"
        return 0
    fi
    # The update path: an anti-join on the natural key within the staged window. A duplicate
    # carries the same time, so the window holds every row that could match; a retry of this
    # statement after a crash adds nothing.
    qid="tor-merge-$s-$(date -u +%s)"
    ch_query "INSERT INTO \`$DB\`.\`$t\` SELECT * FROM \`$DB\`.\`$s\`
              WHERE ($key) NOT IN (SELECT $key FROM \`$DB\`.\`$t\` WHERE $col BETWEEN toDateTime($lo) AND toDateTime($hi))
              LIMIT 1 BY $key" \
        --query_id "$qid" --max_insert_threads 2 >&2
    n="$(inserted_rows "$qid")"
    ch_query "DROP TABLE \`$DB\`.\`$s\` $DROP_LIMITS" >&2
    echo "$n"
}

# tor_load_archive <type> <archive name> <listing last-modified>
tor_load_archive() {
    local type="$1" name="$2" lm="$3" month ym url f files bytes t s qid staged rows added
    month="$(tor_month "$name")"; ym="${month/-/}"
    url="$TOR_BASE/$(tor_type_dir "$type")/$name"
    f="$WORK_DIR/dl/$name"
    mkdir -p "$WORK_DIR/dl"
    [ ! -e "$WORK_DIR/BLOCKED" ] || return 1
    log "$name: downloading"
    tor_download "$url" "$f" || return 1
    bytes="$(stat -c %s "$f")"

    declare -A staged_rows=() added_rows=() present_rows=()
    local -a CH_INSERT_ARGS=("${TOR_INSERT_SETTINGS[@]}")
    local counted="$WORK_DIR/members-$ym-$type" files="" empty="" sd_sent="" sd_incomplete=""
    for t in $(tor_type_tables "$type"); do
        s="$(create_staging "$t" "${t}_stage_${ym}")"
        qid="tor-$s-$(date -u +%s)"
        log "$name: parsing into $s"
        # Streamed: xz into tar2tsv.py (one TSV line per archive member) into clickhouse-local.
        # Nothing is unpacked to disk. tar2tsv.py prints the member count on stderr.
        if ! xz -dc "$f" | python3 -I "$DATASET_DIR/tar2tsv.py" $(tor_tar2tsv_args "$t") 2>"$counted" \
             | INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(tor_select "$t" "$f" "$month" "$name")"; then
            ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\` $DROP_LIMITS"
            rm -f "$f"
            die "$name: the parse into $t failed: $(tail -c 300 "$counted" | tr '\n' ' ')"
        fi
        # The archive's member count, read by Python's tarfile rather than by ClickHouse, so the
        # staged counts below are checked against an independent reader.
        [ -n "$files" ] || files="$(tail -n 1 "$counted")"
        [ "$(tail -n 1 "$counted")" = "$files" ] || die "$name: two reads of the archive disagree on its member count"
        # Zero-byte members are skipped by tar2tsv.py and are not in $files. A few are a source
        # defect (32 of 827,997 in server-descriptors-2015-11); many would be a broken archive.
        empty="$(sed -n 's/^empty \([0-9][0-9]*\)$/\1/p' "$counted" | tail -n 1)"
        [[ "$empty" =~ ^[0-9]+$ ]] || die "$name: tar2tsv.py did not report its empty members"
        if [ "$empty" -gt 0 ]; then
            [ $((empty * 100)) -le "$files" ] || die "$name: $empty empty members against $files with content"
            log "$name: skipped $empty empty member(s)"
        fi
        if [ "$t" = tor_server_descriptors ]; then
            sd_sent="$(sed -n 's/^descriptors \([0-9][0-9]*\)$/\1/p' "$counted" | tail -n 1)"
            sd_incomplete="$(sed -n 's/^incomplete \([0-9][0-9]*\)$/\1/p' "$counted" | tail -n 1)"
            [[ "$sd_sent" =~ ^[0-9]+$ && "$sd_incomplete" =~ ^[0-9]+$ ]] \
                || die "$name: tar2tsv.py did not report its descriptor counts"
        fi
        staged="$(inserted_rows "$qid")"
        rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
        [ "$rows" = "$staged" ] || die "$name: $s holds $rows rows but the insert reports $staged"
        staged_rows[$t]="$rows"
    done
    rm -f "$counted"
    [[ "$files" =~ ^[0-9]+$ ]] && [ "$files" -gt 0 ] || die "$name: the archive has no members (count: $files)"

    # The checks against the archive itself, before anything reaches a table readers see.
    case "$type" in
        consensuses)
            [ "${staged_rows[tor_consensuses]}" = "$files" ] \
                || die "$name: $files consensus files but ${staged_rows[tor_consensuses]} staged"
            local want
            want="$(ch_query "SELECT sum(relays) FROM \`$DB\`.tor_consensuses_stage_$ym")"
            [ "$want" = "${staged_rows[tor_consensus_entries]}" ] \
                || die "$name: the consensuses list $want relays but ${staged_rows[tor_consensus_entries]} entries were staged"
            ;;
        server-descriptors)
            # tar2tsv.py's counts, kept from the read above (it ran once for the one table).
            [ "${staged_rows[tor_server_descriptors]}" = "$sd_sent" ] \
                || die "$name: tar2tsv.py sent $sd_sent descriptors but ${staged_rows[tor_server_descriptors]} were staged"
            # Descriptors the source cut off: 193 in 2016-09, 85 in 2026-04. Many would be a
            # broken archive or a broken cut.
            [ $((sd_incomplete * 100)) -le "$files" ] \
                || die "$name: $sd_incomplete incomplete descriptors against $files files"
            [ "$sd_incomplete" = 0 ] || log "$name: dropped $sd_incomplete incomplete descriptor(s)"
            ;;
        exit-lists)
            local lists
            lists="$(ch_query "SELECT uniqExact(list_time) FROM \`$DB\`.tor_exit_lists_stage_$ym")"
            [ "$lists" = "$files" ] || die "$name: $files exit lists but $lists list times staged"
            ;;
    esac

    for t in $(tor_type_tables "$type"); do
        added_rows[$t]="$(tor_merge "$t" "${t}_stage_${ym}")"
        present_rows[$t]="$(tor_present "$t" "$name" "$month")"
    done
    rm -f "$f"

    # After the merge, and recording what the table holds for this archive rather than what this
    # run added: a crash before this line repeats the unit, the repeat adds nothing, and the
    # ledger row it then writes is still the right one.
    for t in $(tor_type_tables "$type"); do
        ch_query "INSERT INTO \`$DB\`.tor_archives (type, archive, month, last_modified, bytes, files, tbl, staged, present, loaded_at)
                  VALUES ('$type', '$name', toDate('$month-01'), toDateTime('$lm:00'), $bytes, $files, '$t', ${staged_rows[$t]}, ${present_rows[$t]}, now())"
    done
    log "$name: $files files; $(for t in $(tor_type_tables "$type"); do printf '%s %s staged, %s new, %s present; ' "$t" "${staged_rows[$t]}" "${added_rows[$t]}" "${present_rows[$t]}"; done)"
}

# tor_present <table> <archive name> <month YYYY-MM> -> rows the table holds from this archive.
# A consensus archive is exactly one month of valid_after; descriptors and exit lists carry the
# archive they were first loaded from (a server descriptor can be in two neighbouring archives,
# and is kept once, under the first).
tor_present() {
    case "$1" in
        tor_consensuses|tor_consensus_entries)
            ch_query "SELECT count() FROM \`$DB\`.\`$1\` WHERE valid_after >= toDateTime('$3-01 00:00:00') AND valid_after < toDateTime('$3-01 00:00:00') + INTERVAL 1 MONTH" ;;
        *)
            ch_query "SELECT count() FROM \`$DB\`.\`$1\` WHERE archive = '$2'" ;;
    esac
}

# tor_run_type <type> - every archive of the type whose (name, Last-Modified) is not in the ledger
tor_run_type() {
    local type="$1" listing done_list pending n=0 name lm
    listing="$(tor_listing "$type")"
    done_list="$WORK_DIR/done-$type.tsv"
    ch_query "SELECT DISTINCT archive, formatDateTime(last_modified, '%Y-%m-%d %H:%i') FROM \`$DB\`.tor_archives WHERE type = '$type'" \
        --format TSV > "$done_list" || die "$type: could not read the ledger"
    pending="$(awk -F'\t' -v ledger="$done_list" 'FILENAME == ledger {seen[$1 "\t" $2] = 1; next} !(($1 "\t" $2) in seen)' \
        "$done_list" - <<<"$listing")"
    # TOR_FROM / TOR_TO (YYYY-MM): smoke tests only. The default is every archive there is.
    pending="$(awk -F'\t' -v from="${TOR_FROM:-0000-00}" -v to="${TOR_TO:-9999-99}" \
        'match($1, /[0-9]{4}-[0-9]{2}\.tar\.xz$/) { m = substr($1, RSTART, 7); if (m >= from && m <= to) print }' <<<"$pending")"
    log "$type: $(grep -c . <<<"$listing") archives listed, $(grep -c . <<<"$pending" || true) to load"
    # Newest first in a backfill would leave the anti-join path doing the work for every older
    # month whose window overlaps; oldest first lets each archive MOVE in unless it overlaps.
    while IFS=$'\t' read -r name lm; do
        [ -n "$name" ] || continue
        [ ! -e "$WORK_DIR/BLOCKED" ] || die "$type: CollecTor refused a request; stopping (remove $WORK_DIR/BLOCKED to retry)"
        tor_load_archive "$type" "$name" "$lm" || {
            [ ! -e "$WORK_DIR/BLOCKED" ] || die "$type: CollecTor refused a request; stopping (remove $WORK_DIR/BLOCKED to retry)"
            die "$type: $name could not be downloaded"
        }
        n=$((n + 1))
    done <<<"$pending"
    log "$type: $n archives loaded"
}

# tor_run - all types, TOR_JOBS at a time
tor_run() {
    local types="${TOR_TYPES:-$TOR_TYPES_DEFAULT}" jobs="${TOR_JOBS:-2}" type
    rm -f "$WORK_DIR/BLOCKED" "$WORK_DIR"/failed-*
    for type in $types; do
        tor_type_dir "$type" >/dev/null
        while [ "$(jobs -rp | wc -l)" -ge "$jobs" ]; do wait -n || true; done
        # die exits the subshell, so the failure is recorded outside it.
        { ( tor_run_type "$type" ) || touch "$WORK_DIR/failed-$type"; } &
    done
    wait
    [ ! -e "$WORK_DIR/BLOCKED" ] || die "CollecTor refused a request; the load is incomplete"
    ! compgen -G "$WORK_DIR/failed-*" >/dev/null \
        || die "failed: $(cd "$WORK_DIR" && ls failed-* | sed 's/^failed-//' | tr '\n' ' ')"
}
