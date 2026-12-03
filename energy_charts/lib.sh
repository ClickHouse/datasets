# Energy-Charts, by Fraunhofer ISE. https://api.energy-charts.info/
#
# European electricity: generation by production type, load, day-ahead prices, cross-border flows,
# installed capacity and the continent's mains frequency at one-second resolution. 39 countries,
# back to 2015, no key and no registration - which is the thing that makes it worth loading, since
# the same numbers from ENTSO-E's own transparency platform need a token.
#
# Two APIS, on purpose. v2 is self-describing: stable series ids, per-series units, a `license`
# field, `available_from`. v1 returns parallel arrays and nothing else. v2 is also thirty times
# more expensive to serve - measured 2026-10-17, one year of German public power is 5.4 MB in
# 2.9 s from v1 and 21 MB in 93 s from v2 - and this is a research institute's free service. So
# the metadata comes from v2 once per country and lands in energy_charts_series; the bulk comes
# from v1 and is read through that mapping. A v1 series name with no entry in the mapping fails
# the load rather than being dropped (see convert.py).
#
# POLITENESS. The API rate-limits, and tightly: measured 2026-10-17, a loop of 39 requests with a
# two-second pause got 27 of them back as 429, and a six-second pause still lost five. So this
# runs ONE request at a time with an eight-second pause and backs off to a minute when it is told
# to. Do not raise EC_JOBS or lower EC_PAUSE - this is a research institute's free service with no
# key and no quota to buy, nothing here is urgent, and the whole backfill is a few thousand
# requests either way.
#
# LICENSING. The data is CC BY 4.0 with attribution to energy-charts.info - except day-ahead
# prices, where the license is per bidding zone and most zones carry EPEX SPOT's "private and
# internal use only" terms. The loader reads the license out of every price response and loads
# only the zones that say CC BY. See energy_charts_price.sql.

EC_API="${EC_API:-https://api.energy-charts.info}"
EC_JOBS="${EC_JOBS:-1}"
EC_PAUSE="${EC_PAUSE:-8}"          # seconds between requests, per worker
EC_FROM_YEAR="${EC_FROM_YEAR:-2014}"

# The license a price zone must carry to be published here. Matched as a prefix because the field
# also names the attribution, which changes.
EC_OPEN_LICENSE='CC BY 4.0'

# ec_get <query path> <dest>
# One request, with the retry policy the API's 429s require: back off and try again rather than
# hammer. Returns non-zero after the last attempt, having said why.
ec_get() {
    local path="$1" dest="$2" attempt code
    for attempt in 1 2 3 4 5; do
        code="$(curl -sS --max-time 300 --compressed -o "$dest" -w '%{http_code}' \
                -H 'Accept: application/json' "$EC_API/$path" 2>/dev/null || echo 000)"
        case "$code" in
            200) [ -s "$dest" ] && { sleep "$EC_PAUSE"; return 0; }
                 warn "$path: 200 with an empty body"; ;;
            429) log "$path: rate limited, waiting $((attempt * 20))s" ;;
            404|400) return 2 ;;   # no data for this country/period; not an error
            *) warn "$path: HTTP $code" ;;
        esac
        sleep $((attempt * 20))
    done
    return 1
}

# ec_json <file> <python expression over `d`>   - a scalar out of a response, or '' 
ec_json() { python3 -c "
import json,sys
try: d = json.load(open(sys.argv[1]))
except Exception: sys.exit(0)
v = ($2)
print('' if v is None else v)" "$1" 2>/dev/null; }

# ec_countries - the country codes the API accepts, from its own catalog rather than a list here.
# A country added upstream is then loaded without an edit; one removed stops being asked for.
ec_countries() {
    local cat="$WORK_DIR/catalog.json"
    [ -s "$cat" ] || ec_get "v2" "$cat" || die "could not read the API catalog"
    python3 -c "
import json,sys
d = json.load(open(sys.argv[1]))
for e in d['endpoints']:
    if e['path'] == '/v2/public_power':
        for p in e['parameters']:
            if p['name'] == 'country':
                print('\n'.join(p['allowed_values'] or []))
" "$cat"
}

# ec_zones - the bidding zones the price endpoint accepts. Which of them may be published is a
# license question answered per zone at load time, not here.
ec_zones() {
    local spec="$WORK_DIR/openapi.json"
    [ -s "$spec" ] || ec_get "openapi.json" "$spec" || die "could not read the OpenAPI spec"
    python3 -c "
import json,sys
d = json.load(open(sys.argv[1]))
print('\n'.join(d['components']['schemas']['BiddingZoneV2']['enum']))
" "$spec"
}

# ec_scope_of <country> - 'aggregate' for the two roll-ups the API hides among the countries,
# 'country' for everything else. See energy_charts.sql; EIA-930 sets the same trap.
ec_scope_of() { case "$1" in eu|all) echo aggregate ;; *) echo country ;; esac; }

################################################################################
# Series metadata: one v2 request per (endpoint, country), stored in energy_charts_series.
################################################################################

# ec_refresh_series <endpoint> <key=value query> <country key> -> prints "<available_from> <license>"
# Asks v2 for a single interval, which is cheap, and records every series it describes.
ec_refresh_series() {
    local endpoint="$1" query="$2" key="$3"
    local f="$WORK_DIR/meta-$endpoint-$key.json"
    ec_get "v2/$endpoint?$query" "$f" || return $?
    local tsv="$WORK_DIR/series-$endpoint-$key.tsv"
    python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))
endpoint, key = sys.argv[2], sys.argv[3]
top = d.get('unit') or ''
lic = d.get('license') or ''
tz  = d.get('timezone') or ''
iv  = d.get('interval_minutes') or 0
def esc(s): return str(s).replace('\\\\', '\\\\\\\\').replace('\t', ' ').replace('\n', ' ')
with open(sys.argv[4], 'w') as out:
    for s in d.get('series') or []:
        out.write('\t'.join(map(esc, [endpoint, key, s['id'], s.get('name', ''),
                                      s.get('description', ''), s.get('unit') or top,
                                      lic, tz, iv])) + '\n')
" "$f" "$endpoint" "$key" "$tsv" || return 1
    [ -s "$tsv" ] || return 2
    # Named columns, because the table has a checked_at DEFAULT now() that the file does not.
    ch --input_format_tsv_empty_as_default 1 --query \
        "INSERT INTO \`$DB\`.energy_charts_series
         (endpoint, country, series, name, description, unit, license, timezone, interval_minutes)
         FORMAT TSV" < "$tsv" || return 1
    printf '%s\t%s\n' "$(ec_json "$f" "d.get('available_from')")" "$(ec_json "$f" "d.get('license')")"
}

# ec_map_file <endpoint> - name -> (id, unit) for convert.py, out of energy_charts_series.
#
# Across all countries, not one. The mapping from a human name to a stable id is a property of the
# API, not of a country: "Fossil gas" is `fossil_gas` everywhere. Which countries have which
# series is data, and it changes over time - Switzerland reported fossil gas in 2015 and does not
# now, so a map built from Switzerland's metadata today cannot read Switzerland's 2015.
#
# If a name ever did map to two different ids the union would be ambiguous, so that fails rather
# than picking one.
ec_map_file() {
    local endpoint="$1"
    local f="$WORK_DIR/map-$endpoint.tsv"
    ch_query "SELECT name, any(series), any(unit) FROM \`$DB\`.energy_charts_series FINAL
              WHERE endpoint = '$endpoint' GROUP BY name
              HAVING uniqExact(series) = 1 FORMAT TSV" > "$f.tmp"
    local ambiguous
    ambiguous="$(ch_query "SELECT count() FROM (SELECT name FROM \`$DB\`.energy_charts_series FINAL
                           WHERE endpoint = '$endpoint' GROUP BY name HAVING uniqExact(series) > 1)")"
    [ "${ambiguous:-0}" = 0 ] || die "$endpoint: $ambiguous series name(s) map to more than one id"
    [ -s "$f.tmp" ] || die "$endpoint: no series metadata; refresh it first"
    mv -f "$f.tmp" "$f"
    echo "$f"
}

################################################################################
# Loading one unit: a year of one country from one endpoint.
################################################################################

# No partition swap, and therefore a high-water mark. The tables are unpartitioned - see
# energy_charts.sql - so a country-year cannot be replaced atomically; it is appended, and a
# failed insert undoes its own parts by name.
#
# A finished year is fetched once and never again, which the ledger guarantees. The CURRENT year
# is re-requested every day, and appending it whole would duplicate everything already loaded -
# so the loader asks the table for the newest timestamp it holds for this unit and convert.py
# drops anything at or before it.
#
# The cost: a revision to an already-loaded interval is not picked up. ENTSO-E does revise, and
# the remedy is EC_REDO=1 with the table dropped first rather than a silent daily rewrite.
ec_high_water() {
    local endpoint="$1" key="$2" year="$3"
    local q
    case "$endpoint" in
        public_power) q="SELECT max(time) FROM \`$DB\`.energy_charts WHERE country = '$key' AND toYear(time) = $year" ;;
        price)        q="SELECT max(time) FROM \`$DB\`.energy_charts_price WHERE bidding_zone = '$key' AND toYear(time) = $year" ;;
        cbet)         q="SELECT max(time) FROM \`$DB\`.energy_charts_cross_border WHERE kind = 'scheduled' AND country = '$key' AND toYear(time) = $year" ;;
        cbpf)         q="SELECT max(time) FROM \`$DB\`.energy_charts_cross_border WHERE kind = 'physical' AND country = '$key' AND toYear(time) = $year" ;;
        *) echo 0; return ;;
    esac
    ch_query "SELECT ifNull(toUnixTimestamp(($q)), 0)" 2>/dev/null || echo 0
}

# ec_note <endpoint> <key> <year> <rows> <points> <bytes>
#
# `rows` accumulates. energy_charts_loaded is a ReplacingMergeTree keyed on
# (endpoint, country, year) and the current year is topped up from a high-water mark every day,
# so writing what this run added means the row for 2026 holds one day's worth while the table
# holds the year - 81,517,172 claimed against 91,740,558 actual on 2026-11-14, a 12.5% gap that
# grows all year and resets every January. The same mistake as neso's.
#
# A past year is fetched once and the addition is to zero, so nothing changes for the 450-odd
# rows that are not the current year. A reload of a year with its rows deleted first has to
# clear that year's ledger row too, or this keeps counting from the old total.
ec_note() {
    local prev
    prev="$(ch_query "SELECT ifNull(max(rows), 0) FROM \`$DB\`.energy_charts_loaded FINAL
                      WHERE endpoint = '$1' AND country = '$2' AND year = $3" 2>/dev/null || echo 0)"
    ch_query "INSERT INTO \`$DB\`.energy_charts_loaded (endpoint, country, year, rows, points, bytes)
              VALUES ('$1', '$2', $3, $(( ${prev:-0} + $4 )), $5, $6)" >/dev/null
}

# ec_load_unit <endpoint> <key> <year>
# One request, one conversion, one append, one ledger row. Everything the populate and update
# scripts do is this in a loop.
#
# The year is a UTC year, and the request says so in ISO 8601 with a Z. Asked for `start=2025-01-01`
# the API reads the date in the country's own timezone, so a German year begins at 23:00 UTC on
# 31 December and the response spills eighty-four quarter-hours into the previous year - which
# would have them loaded once as the tail of 2025 and again as the head of 2024. convert.py then
# filters to the year as well, so a unit of work can only ever write rows inside the year it is
# named after.
ec_load_unit() {
    local endpoint="$1" key="$2" year="$3"
    local table query kind step scope map=/dev/null
    local endpoint_key="$endpoint"
    local tag="$endpoint/$key/$year"
    local json="$WORK_DIR/$endpoint-$key-$year.json"
    local tsv="$WORK_DIR/$endpoint-$key-$year.tsv"
    local args=()

    case "$endpoint" in
        public_power)
            table=energy_charts; scope="$(ec_scope_of "$key")"
            query="public_power?country=$key&start=$year-01-01T00:00Z&end=$year-12-31T23:59Z"
            args=("$key" "$scope" "$year") ;;
        price)
            table=energy_charts_price
            query="price?bzn=$(python3 -c "import urllib.parse,sys;print(urllib.parse.quote(sys.argv[1]))" "$key")&start=$year-01-01T00:00Z&end=$year-12-31T23:59Z"
            args=("$key" "$year") ;;
        cbet|cbpf)
            table=energy_charts_cross_border
            [ "$endpoint" = cbet ] && kind=scheduled || kind=physical
            query="$endpoint?country=$key&start=$year-01-01T00:00Z&end=$year-12-31T23:59Z"
            args=("$key" "$kind" "$year") ;;
        installed_power)
            # No years here - one request carries the whole history - so the unit is the time step
            # and the ledger records it as its own endpoint, there being no year to tell the two
            # apart. `year` stays 0. Re-running it would double the table, which is why the ledger
            # is the only guard and EC_REDO needs the table dropped first.
            table=energy_charts_installed
            step="$year"
            query="installed_power?country=$key&time_step=$step"
            args=("$key" "$step"); endpoint_key="installed_power_$step"; year=0 ;;
        frequency)
            # A unit is one day: the endpoint refuses a wider interval. A second of grid frequency
            # in 2023 is not going to be revised, so the ledger alone keeps a day from being
            # loaded twice and no high-water mark is needed.
            table=energy_charts_frequency
            query="frequency?start=$key&end=$key"   # the "key" of this unit is a date
            year=0; args=() ;;
        *) die "unknown endpoint $endpoint" ;;
    esac

    local rc=0
    ec_get "$query" "$json" || rc=$?
    if [ "$rc" = 2 ]; then
        # The API's way of saying a country has no data for this period: it clamps `start` to the
        # first timestamp it has and then complains that start is past end. Recorded as an empty
        # year so that it is never asked for again.
        ec_note "$endpoint_key" "$key" "$year" 0 0 0
        return 0
    fi
    [ "$rc" = 0 ] || { warn "$tag: could not be fetched"; return 1; }
    local bytes; bytes="$(stat -c %s "$json")"

    # A price zone whose license forbids republication is dropped here, before anything is parsed.
    if [ "$endpoint" = price ]; then
        local lic; lic="$(ec_json "$json" "d.get('license_info')")"
        case "$lic" in
            "$EC_OPEN_LICENSE"*) ;;
            *) log "$tag: skipped, the source licenses this zone as: ${lic:0:60}…"
               ec_note "$endpoint_key" "$key" "$year" 0 0 "$bytes"; rm -f "$json"; return 0 ;;
        esac
    fi

    [ "$endpoint" = frequency ] || [ "$endpoint" = price ] || map="$(ec_map_file "$endpoint")"
    local after=0
    [ "$endpoint" = installed_power ] || [ "$endpoint" = frequency ] \
        || after="$(ec_high_water "$endpoint" "$key" "$year")"
    local points
    points="$(python3 "$DATASET_DIR/convert.py" "$endpoint" "$json" "$map" "${args[@]+"${args[@]}"}" --after "${after:-0}" \
              > "$tsv" 2> "$tsv.err"; grep -o 'points=[0-9]*' "$tsv.err" | cut -d= -f2)" || true

    # A name the map does not have is usually a series this country stopped reporting years ago,
    # and the metadata request that built the map asked about today. So ask about THIS year once,
    # add whatever comes back, and try again - the union is global, so a name learned from one
    # country's history is available to every other country for free. If it still does not
    # resolve, the load fails, which is the point: a production type nobody can name should stop
    # the loader rather than vanish into a filter.
    if [ -z "$points" ] && [ "$endpoint" != installed_power ] \
       && grep -q 'is not in the series map' "$tsv.err" 2>/dev/null; then
        log "$tag: an unknown series; asking the API what it published that year"
        if ec_refresh_series "$endpoint" "country=$key&start=$year-06-01&end=$year-06-01" "$key" >/dev/null 2>&1; then
            map="$(ec_map_file "$endpoint")"
            points="$(python3 "$DATASET_DIR/convert.py" "$endpoint" "$json" "$map" "${args[@]+"${args[@]}"}" --after "${after:-0}" \
                      > "$tsv" 2> "$tsv.err"; grep -o 'points=[0-9]*' "$tsv.err" | cut -d= -f2)" || true
        fi
    fi

    if [ -z "$points" ]; then
        warn "$tag: $(tail -2 "$tsv.err" | tr '\n' ' ')"
        rm -f "$json" "$tsv" "$tsv.err"; return 1
    fi
    rm -f "$json" "$tsv.err"

    if [ ! -s "$tsv" ]; then
        ec_note "$endpoint_key" "$key" "$year" 0 "$points" "$bytes"; rm -f "$tsv"; return 0
    fi

    local qid rows
    qid="ec-$endpoint-$key-$year-$(date -u +%s)"
    # --query_id explicitly: ch_insert_file does not read INSERT_QUERY_ID, and without the id
    # inserted_rows finds nothing in query_log and every load looks like it wrote zero rows.
    if ! ch_insert_file "$table" "$tsv" TSV --query_id "$qid"; then
        warn "$tag: the insert failed"
        drop_parts_of "$table" "$qid"
        rm -f "$tsv"; return 1
    fi
    rm -f "$tsv"
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        # For the current year this is the normal answer once the day's data is already in.
        log "$tag: nothing newer than what is already loaded"
        ec_note "$endpoint_key" "$key" "$year" 0 "$points" "$bytes"
        return 0
    fi
    ec_note "$endpoint_key" "$key" "$year" "$rows" "$points" "$bytes"
    log "$tag: $(printf "%'d" "$rows") rows"
}
