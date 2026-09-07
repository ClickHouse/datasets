# NOAA National Data Buoy Center. https://www.ndbc.noaa.gov/
NDBC_BASE="https://www.ndbc.noaa.gov"
NDBC_HIST="$NDBC_BASE/data/historical/stdmet"

# ndbc_file_list -> "station year filename" per line, cached (the index page is 34000 links).
ndbc_file_list() {
    local out="$WORK_DIR/files.txt"
    if [ ! -s "$out" ]; then
        log "listing the historical archive"
        curl -fsS --max-time 600 --retry 5 --retry-delay 5 "$NDBC_HIST/" \
            | grep -oE '[0-9a-z]{5}h[0-9]{4}\.txt\.gz' | sort -u \
            | sed -E 's/^(.{5})h([0-9]{4})\.txt\.gz$/\1 \2 \1h\2.txt.gz/' > "$out.tmp"
        [ -s "$out.tmp" ] || die "the archive index returned nothing"
        mv "$out.tmp" "$out"
        log "$(wc -l < "$out") station-years, $(awk '{print $1}' "$out" | sort -u | wc -l) stations, $(awk '{print $2}' "$out" | sort -u | wc -l) years"
    fi
    cat "$out"
}

# ndbc_load_year <table> <year>: fetches every station's file for that year in parallel, converts them
# and inserts the lot in one go. One insert per year keeps the part count sane.
#
# Each converter writes its own file rather than sharing a pipe: eight of them writing to one stdout
# interleave, because a write past PIPE_BUF is not atomic, and the result is rows spliced together in
# the middle - a timestamp arriving where an air temperature should be.
ndbc_load_year() {
    local t="$1" y="$2" list dir
    list="$(ndbc_file_list | awk -v y="$y" '$2 == y {print $1, $3}')"
    [ -n "$list" ] || return 0
    dir="$WORK_DIR/year-$y"; rm -rf "$dir"; mkdir -p "$dir"
    NDBC_TMP="$dir" printf '%s\n' "$list" > "$dir/list.txt"
    NDBC_TMP="$dir" xargs -a "$dir/list.txt" -P "${NDBC_PARALLEL:-8}" -L1 bash -c '
        curl -fsS --max-time 300 --retry 5 --retry-delay 3 "$NDBC_HIST/$1" \
            | gunzip 2>/dev/null | python3 "$NDBC_CONVERT" "$0" > "$NDBC_TMP/$0.tsv" || true'
    cat "$dir"/*.tsv 2>/dev/null \
        | ch --query "INSERT INTO \`$DB\`.\`$t\` FORMAT TSV" \
             --input_format_null_as_default 0 --max_insert_block_size 1048576
    rm -rf "$dir"
}

# The station list. NDBC publishes it as XML with everything in attributes, which ClickHouse's XML
# reader does not map, so the attributes are pulled out of each <station .../> line directly.
ndbc_load_stations() {
    local s
    cd "$WORK_DIR"
    fetch "$NDBC_BASE/activestations.xml" activestations.xml
    s="$(create_staging ndbc_stations)"
    ch_insert_local "$s" "
        SELECT
            extract(line, 'id=\"([^\"]*)\"') AS station,
            extract(line, 'name=\"([^\"]*)\"') AS name,
            extract(line, 'owner=\"([^\"]*)\"') AS owner,
            extract(line, 'pgm=\"([^\"]*)\"') AS program,
            extract(line, 'type=\"([^\"]*)\"') AS type,
            toFloat32OrZero(extract(line, 'lat=\"([^\"]*)\"')) AS lat,
            toFloat32OrZero(extract(line, 'lon=\"([^\"]*)\"')) AS lon,
            toFloat32OrZero(extract(line, 'elev=\"([^\"]*)\"')) AS elevation,
            extract(line, 'met=\"([^\"]*)\"') = 'y' AS meteorological,
            extract(line, 'currents=\"([^\"]*)\"') = 'y' AS currents,
            extract(line, 'waterquality=\"([^\"]*)\"') = 'y' AS water_quality,
            extract(line, 'dart=\"([^\"]*)\"') = 'y' AS dart
        FROM file('activestations.xml', LineAsString)
        WHERE line LIKE '%<station %'"
    replace_from_staging ndbc_stations "$s"
    log "ndbc_stations: $(table_rows ndbc_stations) stations"
}
