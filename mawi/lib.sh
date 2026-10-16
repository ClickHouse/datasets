# The MAWI Working Group traffic archive: https://mawi.wide.ad.jp/mawi/
#
#   samplepoint-<A..G>/<year>/<YYYYMMDDHHMM>.html      the per-trace analysis page
#   samplepoint-<A..G>/<year>/<YYYYMMDDHHMM>.pcap.gz   the capture itself
#
# WIDE has captured a transit link of a Japanese academic backbone and published it since 1999:
# an hour at a time in the early years, fifteen minutes a day from 2006. Every trace has an
# analysis page of fixed-format text - volume, rate, protocol breakdown, and on the older pages a
# packet size histogram and flow and address counts - and those pages are what this loader reads.
#
# The pcap itself is not loaded. One daily trace is 3.7 GB gzipped and 151 million packets, the F
# series alone is tens of terabytes, and decoding all of it would be months of CPU to produce a
# trillion rows that are mostly truncated at 96 bytes anyway. The archive is public and the files
# are linked from every row of mawi_traces; the README says how to pull one.
#
# Three at a time. This is a university server with no CDN in front of it, run for the research
# community, and the whole backfill is ~50,000 small pages - there is no hurry.

MAWI_BASE="${MAWI_BASE:-https://mawi.wide.ad.jp/mawi}"
MAWI_SAMPLEPOINTS="${MAWI_SAMPLEPOINTS:-A B C D E F G}"
MAWI_JOBS="${MAWI_JOBS:-3}"
MAWI_CURL=(curl -sS --fail --retry 5 --retry-delay 3 --max-time 300 -L)

mawi_listing() {
    local url="$1"
    local cache="$STATE_DIR/listing/$(echo "$url" | tr -c 'a-zA-Z0-9' '-').html"
    mkdir -p "$STATE_DIR/listing"
    local ttl=2592000
    case "$url" in *"/$(date -u +%Y)/") ttl=3600 ;; esac
    if [ ! -s "$cache" ] || [ "$(( $(date +%s) - $(stat -c %Y "$cache") ))" -gt "$ttl" ]; then
        "${MAWI_CURL[@]}" "$url" -o "$cache.tmp" 2>/dev/null || return 1
        mv "$cache.tmp" "$cache"
    fi
    cat "$cache"
}

# mawi_years <samplepoint>
mawi_years() {
    # The index links years as bare directory names; some samplepoints also link individual
    # special captures (20070109/) which are not year directories and are filtered out by length.
    mawi_listing "$MAWI_BASE/samplepoint-$1/" \
        | grep -oE 'href=["]?[0-9]{4}/' | grep -oE '^href=["]?[0-9]{4}' | grep -oE '[0-9]{4}$' \
        | sort -u || true
}

# mawi_traces_of <samplepoint> <year> - every trace id the year page links.
#
# The listing writes hrefs unquoted - `<a href=202601011400.html>` - so a pattern expecting quotes
# finds nothing at all, silently, and the whole samplepoint reads as empty.
mawi_traces_of() {
    mawi_listing "$MAWI_BASE/samplepoint-$1/$2/" \
        | grep -oE '[0-9]{12}\.html' | grep -oE '^[0-9]{12}' | sort -u || true
}

# mawi_months <samplepoint> - "<YYYYMM> <trace count>" for every month that has traces.
#
# Every year page is read first and the ids pooled, then bucketed by month *once*. Counting per
# year instead emits a month twice when its traces are linked from two year pages - which MAWI
# does around the turn of a year - and the populate then enqueues that month twice and loads every
# trace in it twice. samplepoint-B's December 2002 arrived three times that way.
mawi_months() {
    local sp="$1" y
    for y in $(mawi_years "$sp"); do
        mawi_traces_of "$sp" "$y"
    done | sort -u | cut -c1-6 | sort | uniq -c | awk '{print $2, $1}'
}

mawi_ledger_count() {
    ch_query "SELECT traces FROM \`$DB\`.mawi_files FINAL WHERE samplepoint = '$1' AND month = '$2'" 2>/dev/null || true
}

# mawi_load_unit <samplepoint> <YYYYMM>
mawi_load_unit() {
    local sp="$1" ym="$2"
    local y="${ym:0:4}" dir n total=0 rows tid
    dir="$WORK_DIR/$sp-$ym"; rm -rf "$dir"; mkdir -p "$dir/pages"

    # Only the traces that are not already loaded. Without this the unit is not idempotent: the
    # populate re-runs a month whenever the archive lists more traces than the ledger counted - a
    # page that failed once is enough - and a re-run that reloads the whole month doubles every
    # trace in it. That is how samplepoint-F's Decembers ended up with 60 rows for 30 traces.
    local have
    have=" $(ch_query "SELECT arrayStringConcat(groupArray(trace_id), ' ') FROM \`$DB\`.mawi_traces
                       WHERE samplepoint = '$sp' AND substring(trace_id, 1, 6) = '$ym'" 2>/dev/null) "
    for tid in $(mawi_traces_of "$sp" "$y" | sort -u | awk -v m="$ym" 'substr($0,1,6) == m'); do
        [[ "$have" == *" $tid "* ]] && continue
        "${MAWI_CURL[@]}" "$MAWI_BASE/samplepoint-$sp/$y/$tid.html" -o "$dir/pages/$tid.html" 2>/dev/null \
            || rm -f "$dir/pages/$tid.html"
    done
    n="$(ls "$dir/pages" 2>/dev/null | wc -l)"
    [ "$n" -gt 0 ] || { rm -rf "$dir"; return 0; }

    if ! python3 "$DATASET_DIR/parse.py" "$sp" "$dir" "$dir"/pages/*.html >/dev/null 2>"$dir/parse.err"; then
        warn "$sp $ym: parse failed: $(tail -1 "$dir/parse.err")"; rm -rf "$dir"; return 1
    fi

    load_one() { # load_one <table> <file> <SELECT body>
        local table="$1" file="$2" body="$3" qid
        [ -s "$dir/$file" ] || return 0
        qid="mawi-$table-$sp-$ym-$(date -u +%s)"
        if ! INSERT_QUERY_ID="$qid" ch_insert_local "$table" "
            SELECT $body FROM file('$dir/$file', JSONEachRow)" --input_format_null_as_default 0; then
            warn "$sp $ym: $table failed"; drop_parts_of "$table" "$qid"; return 1
        fi
        total=$((total + $(inserted_rows "$qid")))
    }

    # Declared casts rather than inference: the JSON the parser writes has nulls in columns that
    # are absent from the recent pages and present on the old ones, and an inferred type would
    # differ between a 1999 month and a 2026 one.
    load_one mawi_traces traces.jsonl "
        toString(samplepoint) AS samplepoint, toString(trace_id) AS trace_id,
        parseDateTimeBestEffortOrZero(toString(start_time)) AS start_time,
        parseDateTimeBestEffortOrNull(toString(end_time)) AS end_time,
        toFloat64(total_seconds) AS total_seconds, toFloat64(packets) AS packets,
        toFloat64(captured_mb) AS captured_mb, toFloat64(file_size_mb) AS file_size_mb,
        toFloat64(cap_size_mb) AS cap_size_mb, toUInt32OrNull(toString(cap_len)) AS cap_len,
        toFloat64(avg_rate_mbps) AS avg_rate_mbps, stddev_mbps,
        toUInt64OrNull(toString(flows)) AS flows, avg_packets_per_flow,
        toUInt64OrNull(toString(ipv4_addresses)) AS ipv4_addresses,
        toUInt64OrNull(toString(ipv6_addresses)) AS ipv6_addresses,
        toString(dump_file) AS dump_file" || { rm -rf "$dir"; return 1; }
    load_one mawi_protocols protocols.jsonl "
        toString(samplepoint) AS samplepoint, toString(trace_id) AS trace_id,
        toString(protocol) AS protocol, toString(parent) AS parent, toUInt8(depth) AS depth,
        toFloat64(packets) AS packets, toFloat32(packets_pct) AS packets_pct,
        toFloat64(bytes) AS bytes, toFloat32(bytes_pct) AS bytes_pct,
        toFloat32(bytes_per_packet) AS bytes_per_packet" || { rm -rf "$dir"; return 1; }
    load_one mawi_packet_sizes packet_sizes.jsonl "
        toString(samplepoint) AS samplepoint, toString(trace_id) AS trace_id,
        toUInt32(size_min) AS size_min, toUInt32(size_max) AS size_max,
        toUInt64(packets) AS packets"

    # The counts are what the month now holds, not what this run added - the unit is incremental,
    # so an "added" count would drift away from the table on the second visit.
    local prev_traces prev_rows
    prev_traces="$(ch_query "SELECT traces FROM \`$DB\`.mawi_files FINAL
                             WHERE samplepoint = '$sp' AND month = '$ym'" 2>/dev/null)"
    prev_rows="$(ch_query "SELECT rows_loaded FROM \`$DB\`.mawi_files FINAL
                           WHERE samplepoint = '$sp' AND month = '$ym'" 2>/dev/null)"
    ch_query "INSERT INTO \`$DB\`.mawi_files (samplepoint, month, traces, rows_loaded)
              VALUES ('$sp', '$ym', ${prev_traces:-0} + $n, ${prev_rows:-0} + $total)" >/dev/null
    rm -rf "$dir"
    log "$sp $ym: $n trace(s), $(printf "%'d" "$total") rows"
}
