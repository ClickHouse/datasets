# BGP: the RouteViews and RIPE RIS MRT archives.
#
#   RouteViews   https://archive.routeviews.org/<collector>/bgpdata/<YYYY.MM>/{RIBS,UPDATES}/
#                  rib.YYYYMMDD.HHMM.bz2       every 2 hours
#                  updates.YYYYMMDD.HHMM.bz2   every 15 minutes
#   RIPE RIS     https://data.ris.ripe.net/<rrcNN>/<YYYY.MM>/
#                  bview.YYYYMMDD.HHMM.gz      every 8 hours
#                  updates.YYYYMMDD.HHMM.gz    every 5 minutes
#
# ClickHouse cannot read MRT, so the loader decodes with bgpdump (libbgpdump, in Ubuntu) and pipes
# its machine-readable output straight into the insert. Measured on route-views2, 2026-09-01: a
# RIB snapshot is 82 MB compressed, 18,942,689 rows, 65 s to decode; a 15-minute updates file is
# 1.5 MB, 256,742 rows, 0.8 s. Nothing is written to local disk except the compressed MRT itself.
#
# bgpdump -m prints one record per line, pipe separated:
#
#   TABLE_DUMP2|ts|B|peer_ip|peer_as|prefix|as_path|proto|next_hop|local_pref|med|communities|AG|aggregator|
#   BGP4MP_ET|ts.us|A|peer_ip|peer_as|prefix|as_path|proto|next_hop|local_pref|med|communities|NAG||
#   BGP4MP_ET|ts.us|W|peer_ip|peer_as|prefix
#
# A withdrawal has six fields and an announcement fourteen, which is why the reader is told to
# allow a variable number of columns. The pipes become tabs before ClickHouse sees them: no field
# bgpdump emits contains a tab, while AS paths and communities are full of spaces and colons, and
# the TSV reader is considerably faster than splitting strings in SQL at this volume.

BGP_ROUTEVIEWS_BASE="${BGP_ROUTEVIEWS_BASE:-https://archive.routeviews.org}"
BGP_RIS_BASE="${BGP_RIS_BASE:-https://data.ris.ripe.net}"
BGP_KINDS="${BGP_KINDS:-ribs updates}"
BGP_JOBS="${BGP_JOBS:-8}"
BGP_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 1800 -L)

# Scope. The full archive is not a thing that can be loaded: every collector's every update, over
# twenty-seven years, is tens of trillions of rows. The defaults are chosen to be the most of this
# archive that can actually finish, and every one of them is an environment variable.
#
#   ribs     one snapshot per collector per day, every collector, the whole archive.
#            ~19 M rows per collector-day today, far fewer in the early years.
#   updates  full fidelity, but only the two longest-running collectors by default - route-views2
#            (RouteViews, from 2001.10) and rrc00 (RIS, from 1999.09). ~25 M rows per collector-day.
#
# Widening updates to every collector multiplies it by about fifty. Do that deliberately:
#
#   BGP_UPDATE_COLLECTORS="$(all of them)" ./bgp/populate/run.sh
#
BGP_RIB_COLLECTORS="${BGP_RIB_COLLECTORS:-}"            # empty means every discovered collector
BGP_UPDATE_COLLECTORS="${BGP_UPDATE_COLLECTORS:-route-views2 rrc00}"
BGP_FROM="${BGP_FROM:-}"                                # YYYY-MM-DD, inclusive; empty means the start
BGP_TO="${BGP_TO:-}"

bgp_listing() {
    local url="$1"
    local cache="$STATE_DIR/listing/$(echo "$url" | tr -c 'a-zA-Z0-9' '-').html"
    mkdir -p "$STATE_DIR/listing"
    # A month that is over never gains a file. Only the current month is re-listed.
    local ttl=2592000
    case "$url" in *"$(date -u +%Y.%m)"*) ttl=3600 ;; esac
    if [ ! -s "$cache" ] || [ "$(( $(date +%s) - $(stat -c %Y "$cache") ))" -gt "$ttl" ]; then
        "${BGP_CURL[@]}" "$url" -o "$cache.tmp" 2>/dev/null || return 1
        mv "$cache.tmp" "$cache"
    fi
    cat "$cache"
}

# bgp_discover - every collector that actually archives, as "<collector> <project> <base url>".
#
# RouteViews' front page lists collectors as telnet:// hosts, and those names do not all match the
# archive directory names (route-views.chile is listed and has no bgpdata/). So the list is taken
# from the page, mapped to directory names, and then each one is confirmed by asking for its
# bgpdata/ - the archive is the authority on what the archive holds.
bgp_discover() {
    local f="$STATE_DIR/collectors.tsv" c url
    if [ -s "$f" ] && [ "$(( $(date +%s) - $(stat -c %Y "$f") ))" -lt 604800 ]; then
        cat "$f"; return 0
    fi
    : > "$f.tmp"
    for c in $("${BGP_CURL[@]}" "$BGP_ROUTEVIEWS_BASE/" 2>/dev/null \
               | grep -oE 'telnet://[a-z0-9.-]+\.routeviews\.org' \
               | sed 's#telnet://##; s#\.routeviews\.org$##' | sort -u) route-views; do
        url="$BGP_ROUTEVIEWS_BASE/$c/bgpdata/"
        curl -sS --fail --max-time 60 -o /dev/null "$url" 2>/dev/null && printf '%s\trouteviews\t%s\n' "$c" "$url" >> "$f.tmp"
    done
    for c in $(seq -w 0 30); do
        url="$BGP_RIS_BASE/rrc$c/"
        curl -sS --fail --max-time 60 -o /dev/null "$url" 2>/dev/null && printf 'rrc%s\tris\t%s\n' "$c" "$url" >> "$f.tmp"
    done
    sort -u "$f.tmp" > "$f"; rm -f "$f.tmp"
    cat "$f"
}

bgp_project_of() { bgp_discover | awk -F'\t' -v c="$1" '$1 == c {print $2}'; }
bgp_base_of()    { bgp_discover | awk -F'\t' -v c="$1" '$1 == c {print $3}'; }

# bgp_months <collector> - the YYYY.MM directories the collector's archive has.
bgp_months() {
    local c="$1" base
    base="$(bgp_base_of "$c")"
    [ -n "$base" ] || return 1
    bgp_listing "$base" | grep -oE 'href="[0-9]{4}\.[0-9]{2}/"' | grep -oE '[0-9]{4}\.[0-9]{2}' | sort -u || true
}

# bgp_day_files <collector> <kind> <YYYY-MM-DD> - "<filename>" per MRT file of that day.
#
# For ribs only the first snapshot of the day is taken: RouteViews writes one every two hours and
# RIS one every eight, and twelve copies of a routing table that moved by a fraction of a percent
# is not twelve times the information. For updates every file of the day is taken, because that is
# the whole point of the kind.
bgp_day_files() {
    local c="$1" kind="$2" day="$3"
    local ym="${day:0:4}.${day:5:2}" compact="${day//-/}" base dir pat
    base="$(bgp_base_of "$c")"
    [ -n "$base" ] || return 1
    if [ "$(bgp_project_of "$c")" = routeviews ]; then
        case "$kind" in
            ribs)    dir="RIBS/";    pat="rib\.$compact\.[0-9]{4}\.bz2" ;;
            updates) dir="UPDATES/"; pat="updates\.$compact\.[0-9]{4}\.bz2" ;;
        esac
    else
        dir=""
        case "$kind" in
            ribs)    pat="bview\.$compact\.[0-9]{4}\.gz" ;;
            updates) pat="updates\.$compact\.[0-9]{4}\.gz" ;;
        esac
    fi
    local names
    names="$(bgp_listing "$base$ym/$dir" | grep -oE "$pat" | sort -u || true)"
    [ -n "$names" ] || return 0
    if [ "$kind" = ribs ]; then printf '%s\n' "$names" | head -1; else printf '%s\n' "$names"; fi
}

bgp_day_url() {
    local c="$1" kind="$2" day="$3" name="$4"
    local ym="${day:0:4}.${day:5:2}" base dir
    base="$(bgp_base_of "$c")"
    if [ "$(bgp_project_of "$c")" = routeviews ]; then
        case "$kind" in ribs) dir="RIBS/" ;; updates) dir="UPDATES/" ;; esac
    else dir=""; fi
    printf '%s%s/%s%s' "$base" "$ym" "$dir" "$name"
}

################################################################################
# The parse
################################################################################

# bgp_select <kind> <glob>
#
# bgpdump's columns, after '|' has become a tab:
#   1 record type   2 timestamp   3 A|W|B   4 peer ip   5 peer as   6 prefix
#   7 as path       8 protocol    9 next hop  10 local_pref  11 med  12 communities
#   13 AG|NAG       14 aggregator
#
# Every output column is aliased to its target name. ch_insert_local moves rows as FORMAT Native,
# which matches by *name*: an unaliased expression matches nothing and the insert lands no rows
# while exiting zero.
bgp_select() {
    local kind="$1" src="$2" ts_col
    # BGP4MP_ET carries microseconds ('1788220818.433596'); TABLE_DUMP2 carries whole seconds.
    if [ "$kind" = ribs ]; then ts_col="toDateTime(toUInt32OrZero(c2)) AS snapshot_time"
    else                        ts_col="toDateTime64(toFloat64OrZero(c2), 6, 'UTC') AS ts"; fi
    cat <<SQL
WITH splitByChar('/', c6) AS pfx,
     -- AS_SET segments arrive as '{65001,65002}'. The braces are dropped and the members left in
     -- the path in the order bgpdump printed them, so an AS can appear twice and length(as_path)
     -- is a hop count only approximately.
     arrayFilter(x -> x != 0,
                 arrayMap(s -> toUInt32OrZero(s),
                          splitByRegexp('[ ,]', replaceRegexpAll(c7, '[{}]', '')))) AS path
SELECT
    toIPv6(if(position(pfx[1], ':') > 0, pfx[1], '::ffff:' || pfx[1])) AS prefix_ip,
    toUInt8OrZero(pfx[2]) AS prefix_length,
    $ts_col,
    '__COLLECTOR__' AS collector,
    toUInt32OrZero(c5) AS peer_asn,
    toIPv6(if(position(c4, ':') > 0, c4, '::ffff:' || c4)) AS peer_ip,
    __KIND_COL__
    path AS as_path,
    if(empty(path), toUInt32(0), path[-1]) AS origin_asn,
    c8 AS origin_protocol,
    if(c9 = '', toIPv6('::'), toIPv6(if(position(c9, ':') > 0, c9, '::ffff:' || c9))) AS next_hop,
    toUInt32OrZero(c10) AS local_pref,
    toUInt32OrZero(c11) AS med,
    if(c12 = '', [], splitByChar(' ', c12)) AS communities,
    c13 = 'AG' AS atomic_aggregate,
    c14 AS aggregator
FROM file('$src', TSV,
    'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String,
     c9 String, c10 String, c11 String, c12 String, c13 String, c14 String')
WHERE c6 != '' AND position(c6, '/') > 0
SQL
}

# bgp_load_unit <kind> <collector> <YYYY-MM-DD>
#
# The MRT files of the day are fetched, decoded by bgpdump into one stream and inserted in one
# statement. bgpdump is given every file at once rather than one process per file: it is the
# concatenation of their records that is a day, and one pipe means one insert.
bgp_load_unit() {
    local kind="$1" c="$2" day="$3"
    local table dir name url n=0 bytes=0 qid rows sz
    case "$kind" in
        ribs)    table=bgp_ribs ;;
        updates) table=bgp_updates ;;
        *) die "unknown kind: $kind" ;;
    esac
    dir="$WORK_DIR/$kind-$c-$day"; rm -rf "$dir"; mkdir -p "$dir"

    while IFS= read -r name; do
        [ -n "$name" ] || continue
        url="$(bgp_day_url "$c" "$kind" "$day" "$name")"
        if "${BGP_CURL[@]}" "$url" -o "$dir/$name" 2>/dev/null; then
            n=$((n + 1))
            sz="$(stat -c %s "$dir/$name" 2>/dev/null || echo 0)"
            bytes=$((bytes + sz))
        fi
    done < <(bgp_day_files "$c" "$kind" "$day")

    if [ "$n" -eq 0 ]; then
        rm -rf "$dir"
        # Nothing published is a fact about the archive, not a failure. It is recorded as a day
        # with no files so the enumerator stops coming back to it; a day left unrecorded would be
        # retried on every run for ever.
        ch_query "INSERT INTO \`$DB\`.bgp_files (kind, collector, day, files, compressed_bytes, rows_loaded)
                  VALUES ('$kind', '$c', '$day', 0, 0, 0)" >/dev/null
        return 0
    fi

    # bgpdump writes to stdout; the FIFO lets clickhouse-local read it as a file, so the decode and
    # the parse run at the same time and nothing uncompressed ever reaches the disk.
    #
    # The FIFO lives *beside* the download directory, not inside it. Inside, `"$dir"/*` expands to
    # include the FIFO itself and bgpdump sits down to read its own output - which produces no
    # rows and an insert that fails with "No data to insert".
    #
    # bgpdump takes exactly *one* input file. Handed several it prints its usage to stderr and
    # exits, which from the other end of the pipe looks like a day that decoded to nothing - a
    # failed insert with no error of its own. A day of updates is 96 files for a RouteViews
    # collector and 288 for a RIS one, so they are decoded in a loop into the same FIFO: many
    # decoders, one stream, one insert.
    local fifo="$dir.stream"
    rm -f "$fifo"; mkfifo "$fifo"
    ( for f in "$dir"/*; do bgpdump -m -q "$f" 2>/dev/null; done | tr '|' '\t' > "$fifo" ) &
    local decoder=$!

    qid="bgp-$kind-$c-$day"
    local sel; sel="$(bgp_select "$kind" "$fifo")"
    sel="${sel//__COLLECTOR__/$c}"
    # Built as its own variable: inside "${sel//.../...}" a backslash-escaped quote stays a
    # backslash, and `if(c3 = \'W\'` is not SQL. ribs has no kind column at all.
    local kind_col=""
    [ "$kind" = ribs ] || kind_col="if(c3 = 'W', 'W', 'A')::Enum8('A' = 1, 'W' = 2) AS kind,"
    sel="${sel//__KIND_COL__/$kind_col}"

    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "$sel" \
            --input_format_tsv_allow_variable_number_of_columns 1 \
            --input_format_allow_errors_ratio 0.001; then
        warn "$kind $c $day: insert failed"
        wait "$decoder" 2>/dev/null || true
        drop_parts_of "$table" "$qid"
        rm -rf "$dir" "$fifo"; return 1
    fi
    wait "$decoder" 2>/dev/null || true
    rm -f "$fifo"

    rows="$(inserted_rows "$qid")"
    ch_query "INSERT INTO \`$DB\`.bgp_files (kind, collector, day, files, compressed_bytes, rows_loaded)
              VALUES ('$kind', '$c', '$day', $n, $bytes, $rows)" >/dev/null
    rm -rf "$dir"
    log "$kind $c $day: $n file(s), $(printf "%'d" "$rows") rows"
}
