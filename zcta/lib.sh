# ZIP Code Tabulation Areas, every TIGER/Line vintage.
#
# https://www2.census.gov/geo/tiger/ - a work of the US government, public domain.
#
# Two directory names and two column names, because the ZCTAs were redrawn for the 2020
# census: TIGER2012..2019 publish ZCTA5/tl_YYYY_us_zcta510.zip with ZCTA5CE10, and
# TIGER2020..now publish ZCTA520/tl_YYYY_us_zcta520.zip with ZCTA5CE20. 2010 and 2011 have a
# ZCTA5 directory but only per-state files, so the national series starts at 2012.
#
# The USPS product this approximates is at postalpro.usps.com/zcb and cannot be added here:
# it is a paid subscription whose license forbids distributing the data, publishing any
# compilation of it, or building a database from it. See the note in zcta.sql.

ZCTA_BASE="${ZCTA_BASE:-https://www2.census.gov/geo/tiger}"
ZCTA_FIRST="${ZCTA_FIRST:-2012}"
ZCTA_UA="${ZCTA_UA:-ClickHouse public datasets (datasets@clickhouse.com)}"

# zcta_url <year> -> the national file for that vintage, or nothing.
zcta_url() {
    local y="$1"
    if [ "$y" -ge 2020 ]; then
        printf '%s/TIGER%s/ZCTA520/tl_%s_us_zcta520.zip' "$ZCTA_BASE" "$y" "$y"
    else
        printf '%s/TIGER%s/ZCTA5/tl_%s_us_zcta510.zip' "$ZCTA_BASE" "$y" "$y"
    fi
}

# zcta_one <year> - download one vintage, convert it, append it, record it.
zcta_one() {
    local y="$1" url zip dir tsv n staged
    [ "$(ch_query "SELECT count() FROM \`$DB\`.zcta_files FINAL WHERE vintage = $y")" = 0 ] || return 0
    url="$(zcta_url "$y")"
    zip="$WORK_DIR/$y.zip"; dir="$WORK_DIR/$y"; tsv="$WORK_DIR/$y.tsv"
    if ! curl -fsSL --max-time 3600 --retry 3 --retry-delay 10 \
              --speed-limit 10000 --speed-time 300 -A "$ZCTA_UA" -o "$zip" "$url"; then
        rm -f "$zip"; log "$y: not published"; return 0
    fi
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -q -o "$zip" -d "$dir" || { rm -rf "$zip" "$dir"; warn "$y: bad zip"; return 1; }
    rm -f "$zip"
    # One .shp a vintage; its basename is what convert.py wants.
    local base; base="$(find "$dir" -name '*.shp' | head -1)"; base="${base%.shp}"
    [ -n "$base" ] || { rm -rf "$dir"; warn "$y: no shapefile in the archive"; return 1; }
    python3 "$DATASET_DIR/convert.py" "$base" "$y" > "$tsv" 2>"$tsv.stats" \
        || { rm -rf "$dir" "$tsv" "$tsv.stats"; warn "$y: parse failed"; return 1; }
    rm -rf "$dir"

    staged="$(create_staging zcta "zcta_stage_$y")"
    if ! ch --max_insert_block_size=1024 --query \
            "INSERT INTO \`$DB\`.\`$staged\` FORMAT TSV" < "$tsv"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        rm -f "$tsv" "$tsv.stats"; warn "$y: the load failed"; return 1
    fi
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$staged\`")"
    # Thirty thousand-odd areas a vintage. A tenth of that is a truncated download.
    if [ "${n:-0}" -lt 25000 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$staged\`"
        rm -f "$tsv" "$tsv.stats"; warn "$y: only $n areas, expected about 33,000"; return 1
    fi
    append_from_staging zcta "$staged"
    ch_query "INSERT INTO \`$DB\`.zcta_files (vintage, areas) VALUES ($y, $n)"
    log "$y: $(printf "%'d" "$n") areas, $(sed -nE 's/.*points=([0-9]+).*/\1/p' "$tsv.stats") points"
    rm -f "$tsv" "$tsv.stats"
}

# zcta_backfill - every vintage from ZCTA_FIRST to this year.
zcta_backfill() {
    local y
    mkdir -p "$WORK_DIR"
    for y in $(seq "$ZCTA_FIRST" "$(date -u +%Y)"); do
        zcta_one "$y" || true
    done
}
