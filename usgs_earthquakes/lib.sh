# The USGS/ANSS catalog, from the FDSN event web service. https://earthquake.usgs.gov/fdsnws/event/1/
USGS_BASE="https://earthquake.usgs.gov/fdsnws/event/1"
USGS_API="$USGS_BASE/query"
USGS_LIMIT=20000   # the service refuses a query matching more than this; a month never comes close

USGS_STRUCT="time DateTime64(3), latitude Float64, longitude Float64, depth Float32, mag Float32,
    magType LowCardinality(String), nst UInt16, gap Float32, dmin Float32, rms Float32,
    net LowCardinality(String), id String, updated DateTime64(3), place String, type LowCardinality(String),
    horizontalError Float32, depthError Float32, magError Float32, magNst UInt16,
    status LowCardinality(String), locationSource LowCardinality(String), magSource LowCardinality(String)"

# usgs_select <start> <end>   the SELECT for one half-open time range
usgs_select() {
    printf "SELECT * FROM url('%s?format=csv&orderby=time-asc&starttime=%s&endtime=%s', CSVWithNames, '%s')
            SETTINGS input_format_csv_empty_as_default = 1, max_http_get_redirects = 5,
                     http_receive_timeout = 120, http_connection_timeout = 30, max_execution_time = 900" \
        "$USGS_API" "$1" "$2" "$USGS_STRUCT"
}

# usgs_load_range <table> <start> <end>   inserts one range, splitting it if it hits the service limit
usgs_load_range() {
    local t="$1" from="$2" to="$3" n mid
    # Best effort: the count is only there to catch a range too big for the service, and one failed
    # request out of the fifteen hundred this makes must not abort the whole catalog.
    n="$(curl -fsS --max-time 300 --retry 5 --retry-delay 5 \
         "$USGS_BASE/count?format=geojson&starttime=$from&endtime=$to" 2>/dev/null \
         | sed -E 's/.*"count":([0-9]+).*/\1/' || true)"
    if [ -n "$n" ] && [ "$n" -ge "$USGS_LIMIT" ]; then
        # Never seen in practice - the busiest month of the catalog is about 13000 events - but a
        # swarm could produce it, and a silently truncated range would be a hole in the catalog.
        mid="$(sql_scalar "toDate32('$from') + intDiv(dateDiff('day', toDate32('$from'), toDate32('$to')), 2)")"
        [ "$mid" != "$from" ] && [ "$mid" != "$to" ] || die "cannot split $from..$to any further ($n events)"
        log "$from..$to has $n events, splitting at $mid"
        usgs_load_range "$t" "$from" "$mid"
        usgs_load_range "$t" "$mid" "$to"
        return
    fi
    # The service stalls now and then; without a retry one bad month out of fifteen hundred would end
    # the whole catalog, and without the timeouts above the client would wait a day for it.
    local attempt
    for attempt in 1 2 3 4 5; do
        ch_query "INSERT INTO \`$DB\`.\`$t\` $(usgs_select "$from" "$to")" && return 0
        warn "$from..$to failed (attempt $attempt); retrying"
        sleep $((attempt * 10))
    done
    die "could not load $from..$to"
}

# usgs_load_months <table> <first month> <last month, exclusive>
usgs_load_months() {
    local t="$1" m="$2" last="$3" next
    while [ "$m" \< "$last" ]; do
        next="$(date_add "$m" '1 MONTH')"
        usgs_load_range "$t" "$m" "$next"
        [ "$(sql_scalar "toMonth(toDate32('$m'))")" != 1 ] || log "loaded through $m ($(table_rows "$t") events)"
        m="$next"
    done
}
