# Energy-Charts, by Fraunhofer ISE. https://api.energy-charts.info/
#
# European electricity: generation by production type, load, day-ahead prices, cross-border flows,
# installed capacity and the continent's mains frequency at one-second resolution. 39 countries,
# back to 2015, no key and no registration - which is the thing that makes it worth loading, since
# the same numbers from ENTSO-E's own transparency platform need a token.
#
# TWO APIS, ON PURPOSE. v2 is self-describing: stable series ids, per-series units, a `license`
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
# prices, where the licence is per bidding zone and most zones carry EPEX SPOT's "private and
# internal use only" terms. The loader reads the licence out of every price response and loads
# only the zones that say CC BY. See energy_charts_price.sql.

EC_API="${EC_API:-https://api.energy-charts.info}"
EC_JOBS="${EC_JOBS:-1}"
EC_PAUSE="${EC_PAUSE:-8}"          # seconds between requests, per worker
EC_FROM_YEAR="${EC_FROM_YEAR:-2014}"

# The licence a price zone must carry to be published here. Matched as a prefix because the field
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
# licence question answered per zone at load time, not here.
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

# ec_map_file <endpoint> <key> - name -> (id, unit) for convert.py, out of energy_charts_series.
ec_map_file() {
    # Separate statements: bash expands the whole `local` command line before assigning any of
    # it, so `local a="$1" b="$a"` silently reads the caller's `a` instead of this one's.
    local endpoint="$1" key="$2"
    local f="$WORK_DIR/map-$endpoint-$key.tsv"
    ch_query "SELECT name, series, unit FROM \`$DB\`.energy_charts_series FINAL
              WHERE endpoint = '$endpoint' AND country = '$key' FORMAT TSV" > "$f"
    [ -s "$f" ] || die "$endpoint/$key: no series metadata; refresh it first"
    echo "$f"
}

################################################################################
# Loading one unit: a year of one country from one endpoint.
################################################################################

# ec_swap_partitions <table> <staging>
# Replaces only the partitions the staging table holds, leaving every other country and year
# alone. This is why the time-series tables partition by (country, year): a unit of work is then
# exactly a partition, so re-loading one is atomic and exact without mutations, which
# plain_rewritable does not support anyway.
ec_swap_partitions() {
    local t="$1" s="$2" p parts
    compact_staging "$s"
    parts="$(ch_query "SELECT DISTINCT partition_id FROM system.parts
                       WHERE database = '$DB' AND table = '$s' AND active ORDER BY 1")"
    # A unit of work is one partition. If it is not, something has put a timestamp outside the
    # requested year into the staging table and the swap would replace a partition this load has
    # no business touching - so stop rather than overwrite a neighbouring year with a sliver.
    if [ "$(wc -l <<<"$parts")" != 1 ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$t: a single unit produced $(wc -l <<<"$parts") partitions ($(tr '\n' ' ' <<<"$parts")); refusing to swap"
    fi
    for p in $parts; do
        if ch_query "SELECT count() FROM system.parts WHERE database = '$DB' AND table = '$t'
                     AND active AND partition_id = '$p'" | grep -qv '^0$'; then
            ch_query "ALTER TABLE \`$DB\`.\`$t\` REPLACE PARTITION ID '$p' FROM \`$DB\`.\`$s\`"
        else
            ch_query "ALTER TABLE \`$DB\`.\`$s\` MOVE PARTITION ID '$p' TO TABLE \`$DB\`.\`$t\`"
        fi
    done
    ch_query "DROP TABLE \`$DB\`.\`$s\`"
}

# ec_unit_exists <endpoint> <key> <year> - does this unit already have rows in its table?
#
# Which decides how it is loaded. A unit that is not there yet is inserted straight into the
# table: the partition key is the unit, so the rows land where they belong and nothing has to be
# moved. A unit that IS there has to be replaced, which means a staging table and a swap - and
# that costs a CREATE, an OPTIMIZE, a per-file server-side copy and a DROP on object storage,
# about fifty seconds against ten. A backfill is almost entirely the first case and the daily
# update almost entirely the second, so this is worth asking.
#
# Asked of the table rather than of the ledger, because the case that matters is the one where
# they disagree: an insert that committed and then died before its ledger row was written leaves
# rows behind, and taking the direct path again would double them.
ec_unit_exists() {
    local endpoint="$1" key="$2" year="$3" q
    case "$endpoint" in
        public_power)    q="SELECT count() FROM \`$DB\`.energy_charts WHERE country = '$key' AND toYear(time) = $year" ;;
        price)           q="SELECT count() FROM \`$DB\`.energy_charts_price WHERE bidding_zone = '$key' AND toYear(time) = $year" ;;
        cbet)            q="SELECT count() FROM \`$DB\`.energy_charts_cross_border WHERE kind = 'scheduled' AND country = '$key' AND toYear(time) = $year" ;;
        cbpf)            q="SELECT count() FROM \`$DB\`.energy_charts_cross_border WHERE kind = 'physical' AND country = '$key' AND toYear(time) = $year" ;;
        installed_power) q="SELECT count() FROM \`$DB\`.energy_charts_installed WHERE country = '$key' AND time_step = '$year'" ;;
        *) return 1 ;;   # frequency appends and never replaces
    esac
    [ "$(ch_query "$q" 2>/dev/null || echo 0)" != 0 ]
}

# ec_note <endpoint> <key> <year> <rows> <points> <bytes>
ec_note() {
    ch_query "INSERT INTO \`$DB\`.energy_charts_loaded (endpoint, country, year, rows, points, bytes)
              VALUES ('$1', '$2', $3, $4, $5, $6)" >/dev/null
}

# ec_load_unit <endpoint> <key> <year>
# One request, one conversion, one atomic partition swap, one ledger row. Everything the populate
# and update scripts do is this in a loop.
#
# THE YEAR IS A UTC YEAR, and the request says so in ISO 8601 with a Z. Asked for `start=2025-01-01`
# the API reads the date in the country's own timezone, so a German year begins at 23:00 UTC on
# 31 December and the response spills eighty-four quarter-hours into the previous year - which,
# with a partition per country-year, would mean loading 2025 REPLACED the 2024 partition with
# those eighty-four rows. convert.py then filters to the year as well, so that a unit of work can
# only ever touch the one partition it is named after.
ec_load_unit() {
    local endpoint="$1" key="$2" year="$3"
    local table query kind step scope map=/dev/null mode=swap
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
            # apart. `year` stays 0.
            table=energy_charts_installed
            step="$year"
            query="installed_power?country=$key&time_step=$step"
            args=("$key" "$step"); endpoint_key="installed_power_$step"; year=0 ;;
        frequency)
            # The one endpoint that appends rather than swapping: it is limited to three days a
            # request, so a unit is a day, and a partition per day would be sixteen hundred of
            # them. A second of grid frequency in 2023 is not going to be revised, so the ledger
            # alone is enough to keep a day from being loaded twice; a failed insert is undone by
            # name through drop_parts_of.
            table=energy_charts_frequency
            mode=append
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

    # A price zone whose licence forbids republication is dropped here, before anything is parsed.
    if [ "$endpoint" = price ]; then
        local lic; lic="$(ec_json "$json" "d.get('license_info')")"
        case "$lic" in
            "$EC_OPEN_LICENSE"*) ;;
            *) log "$tag: skipped, the source licenses this zone as: ${lic:0:60}…"
               ec_note "$endpoint_key" "$key" "$year" 0 0 "$bytes"; rm -f "$json"; return 0 ;;
        esac
    fi

    [ "$endpoint" = frequency ] || [ "$endpoint" = price ] || map="$(ec_map_file "$endpoint" "$key")"
    local points
    points="$(python3 "$DATASET_DIR/convert.py" "$endpoint" "$json" "$map" "${args[@]+"${args[@]}"}" \
              > "$tsv" 2> "$tsv.err"; grep -o 'points=[0-9]*' "$tsv.err" | cut -d= -f2)" || true
    if [ -z "$points" ]; then
        warn "$tag: $(tail -2 "$tsv.err" | tr '\n' ' ')"
        rm -f "$json" "$tsv" "$tsv.err"; return 1
    fi
    rm -f "$json" "$tsv.err"

    if [ ! -s "$tsv" ]; then
        ec_note "$endpoint_key" "$key" "$year" 0 "$points" "$bytes"; rm -f "$tsv"; return 0
    fi

    local s qid rows target
    qid="ec-$endpoint-$key-$year-$(date -u +%s)"
    # Nothing there yet - and in a backfill that is almost every unit - so skip the staging table
    # and insert where the rows belong. See ec_unit_exists.
    [ "$mode" = append ] || ec_unit_exists "$endpoint" "$key" "${step:-$year}" || mode=append
    if [ "$mode" = append ]; then
        target="$table"
    else
        s="$(create_staging "$table")"; target="$s"
    fi
    # --query_id explicitly: ch_insert_file does not read INSERT_QUERY_ID, and without the id
    # inserted_rows finds nothing in query_log and every load looks like it wrote zero rows.
    if ! ch_insert_file "$target" "$tsv" TSV --query_id "$qid"; then
        warn "$tag: the insert failed"
        if [ "$mode" = append ]; then drop_parts_of "$table" "$qid"
        else ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; fi
        rm -f "$tsv"; return 1
    fi
    rm -f "$tsv"
    rows="$(inserted_rows "$qid")"
    if [ "${rows:-0}" = 0 ]; then
        warn "$tag: the insert wrote no rows from $points point(s); not recording it"
        if [ "$mode" = append ]; then drop_parts_of "$table" "$qid"
        else ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; fi
        return 1
    fi
    [ "$mode" = append ] || ec_swap_partitions "$table" "$s"
    ec_note "$endpoint_key" "$key" "$year" "$rows" "$points" "$bytes"
    log "$tag: $(printf "%'d" "$rows") rows"
}
