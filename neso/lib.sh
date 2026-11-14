# NESO (National Energy System Operator), Great Britain. https://www.neso.energy/data-portal
#
# The GB system operator's own metering: half-hourly national demand since 2001, the generation
# mix and carbon intensity since 2009. A CKAN portal, no key and no registration.
#
# LICENCE. The NESO Open Data Licence permits copying, publishing, distributing, adapting and
# commercial use, with one condition: acknowledge the source as "Supported by National Energy SO
# Open Data". It also reserves NESO's right to throttle a client that degrades the service, which
# is reason enough to fetch twenty-six small files slowly rather than in parallel.
#
# Why this and not energy_charts. Great Britain is in energy_charts as country 'uk', with its
# transmission-level generation mix. What is only here is EMBEDDED generation - the ~17 GW of
# solar and ~6 GW of wind connected to distribution networks, which the operator cannot meter and
# has to estimate, and which is the whole reason British midday demand now dips on a sunny Sunday.
# And the demand series reach back to 2001, eight years before anything else in this collection.

NESO_API="${NESO_API:-https://api.neso.energy/api/3/action}"
NESO_DEMAND_PACKAGE="${NESO_DEMAND_PACKAGE:-historic-demand-data}"
NESO_MIX_PACKAGE="${NESO_MIX_PACKAGE:-historic-generation-mix}"
NESO_FROM_YEAR="${NESO_FROM_YEAR:-2001}"

# The measurement columns of the demand CSV. Listed rather than inferred because the point of
# listing them is to notice when the source adds one: a new interconnector arrives as a new
# column, and a loader that silently ignored it would quietly stop being complete. neso_columns
# compares this list against the file's own header and FAILS if the file has something it does
# not know about.
NESO_DEMAND_SERIES="ND TSD ENGLAND_WALES_DEMAND EMBEDDED_WIND_GENERATION EMBEDDED_WIND_CAPACITY \
EMBEDDED_SOLAR_GENERATION EMBEDDED_SOLAR_CAPACITY NON_BM_STOR PUMP_STORAGE_PUMPING \
SCOTTISH_TRANSFER IFA_FLOW IFA2_FLOW BRITNED_FLOW MOYLE_FLOW EAST_WEST_FLOW NEMO_FLOW NSL_FLOW \
ELECLINK_FLOW VIKING_FLOW GREENLINK_FLOW"

# Not a measurement: a flag, present only in the current-year file, saying whether a settlement
# period has been metered yet or is still NESO's forecast. It becomes the is_forecast column
# rather than a series of its own.
NESO_DEMAND_FLAGS="FORECAST_ACTUAL_INDICATOR"

# The generation mix, by what each column actually is. The source puts fuels, its own sums of
# those fuels, and a carbon intensity in grams per kilowatt hour all in one row; `kind` is what
# keeps a GROUP BY from adding them together.
NESO_MIX_FUELS="GAS COAL NUCLEAR WIND WIND_EMB HYDRO IMPORTS BIOMASS OTHER SOLAR STORAGE"
NESO_MIX_TOTALS="GENERATION LOW_CARBON ZERO_CARBON RENEWABLE FOSSIL"
NESO_MIX_INTENSITY="CARBON_INTENSITY"

# neso_resource <package> <name match> - the download URL of one CKAN resource.
neso_resource() {
    # Separate statements: bash expands the whole `local` command line before assigning any of
    # it, so `local a="$1" b="$a"` reads the caller's `a` - or, under set -u, dies.
    local pkg="$1" want="$2"
    local f="$WORK_DIR/pkg-$pkg.json"
    [ -s "$f" ] || { fetch "$NESO_API/package_show?id=$pkg" "$f" || die "could not read package $pkg"; }
    python3 -c "
import json, sys
d = json.load(open(sys.argv[1]))['result']
want = sys.argv[2]
for r in d.get('resources', []):
    if r.get('format', '').upper() == 'CSV' and want in (r.get('name') or ''):
        print(r['url']); break
" "$f" "$want"
}

# neso_years - the years the demand package publishes, ascending.
neso_years() {
    local f="$WORK_DIR/pkg-$NESO_DEMAND_PACKAGE.json"
    [ -s "$f" ] || { fetch "$NESO_API/package_show?id=$NESO_DEMAND_PACKAGE" "$f" || die "could not read the demand package"; }
    python3 -c "
import json, re, sys
d = json.load(open(sys.argv[1]))['result']
years = set()
for r in d.get('resources', []):
    if r.get('format', '').upper() != 'CSV':
        continue
    m = re.search(r'(20[0-9]{2})', r.get('name') or '')
    if m:
        years.add(int(m.group(1)))
print('\n'.join(str(y) for y in sorted(years)))
" "$f"
}

# neso_check_header <csv> - every measurement column in the file must be one this loader knows.
#
# The whole reason the series are written out above. A column the list does not have is a new
# interconnector or a new estimate, and the right response is to stop and add it, not to load a
# year that is quietly missing a cable.
neso_check_header() {
    local csv="$1" col unknown=""
    for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
        case " SETTLEMENT_DATE SETTLEMENT_PERIOD $NESO_DEMAND_FLAGS $NESO_DEMAND_SERIES " in
            *" $col "*) ;;
            *) unknown="$unknown $col" ;;
        esac
    done
    [ -z "$unknown" ] || die "the demand file has columns this loader does not know:$unknown"
}

# neso_demand_select <csv> - one row per (settlement period, series).
#
# The timestamp. A settlement day is the LOCAL day and a settlement period is thirty real minutes,
# so the day has 46 periods when the clocks go forward and 50 when they go back. Midnight London
# plus (period - 1) half hours is therefore exact on every day of the year, including both of
# those - which is not true of any arithmetic that starts from a wall clock. Verified against
# 2024-03-31, where period 2 is 00:30 and period 3 is 02:00, and 2024-10-27, where periods 4 and
# 6 are both half past one.
#
# The dates are published two ways - "2001-01-01" in the older files and "01-JAN-2024" in the
# newer ones - and parseDateTimeBestEffort reads both, which is what it is good at; the result is
# a Date here rather than a DateTime, so there is no saturation to worry about.
#
# `NA` is dropped rather than stored. There was no Viking Link in 2001 and a flow of zero would
# be a claim that there was one and it carried nothing.
neso_demand_select() {
    local csv="$1" after="${2:-1970-01-01 00:00:00}"
    local col first=1 flag='0'
    # The flag column only exists in the current-year file; everything older is an outturn.
    if head -1 "$csv" | grep -q 'FORECAST_ACTUAL_INDICATOR'; then
        flag="toUInt8(toString(FORECAST_ACTUAL_INDICATOR) = 'F')"
    fi
    {
        # Every column arrives as a String - see neso_csv_structure - and is converted here,
        # explicitly. The date is published two ways, "2001-01-01" in the older files and
        # "01-JAN-2024" in the newer ones, and parseDateTimeBestEffort reads both.
        printf 'WITH toDate(parseDateTimeBestEffortOrNull(toString(SETTLEMENT_DATE))) AS d,\n'
        printf '     toUInt8OrZero(SETTLEMENT_PERIOD) AS p,\n'
        printf '     toDateTime(d, %s) + (p - 1) * 1800 AS t\n' "'Europe/London'"
        printf 'SELECT t AS time, d AS settlement_date, p AS settlement_period,\n'
        printf '       is_forecast, series, toInt32(value) AS value\n'
        printf 'FROM (\n    SELECT SETTLEMENT_DATE, SETTLEMENT_PERIOD, is_forecast, series, value FROM (\n'
        printf '        SELECT SETTLEMENT_DATE, SETTLEMENT_PERIOD, %s AS is_forecast, [' "$flag"

        for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
            case "$col" in SETTLEMENT_DATE|SETTLEMENT_PERIOD|FORECAST_ACTUAL_INDICATOR) continue ;; esac
            [ "$first" = 1 ] || printf ', '
            printf "'%s'" "$col"; first=0
        done
        printf '] AS names, ['
        first=1
        for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
            case "$col" in SETTLEMENT_DATE|SETTLEMENT_PERIOD|FORECAST_ACTUAL_INDICATOR) continue ;; esac
            [ "$first" = 1 ] || printf ', '
            printf 'toFloat64OrNull(toString(`%s`))' "$col"; first=0
        done
        printf "] AS values\n"
        printf "        FROM file('%s', CSVWithNames, '%s')\n" "$csv" "$(neso_csv_structure "$csv")"
        printf '    ) ARRAY JOIN names AS series, values AS value\n)\n'
        printf 'WHERE value IS NOT NULL AND d IS NOT NULL\n'
        printf '  AND p BETWEEN 1 AND 50\n'
        printf '  AND toYear(d) BETWEEN 2000 AND toYear(today()) + 1\n'
        # Only what is not already in the table; see neso_high_water.
        printf "  AND t > toDateTime('%s')\n" "$after"
    }
}

# neso_csv_structure <csv> - every column of the file as a String.
#
# Schema inference reads a sample and gets this file wrong: HYDRO is `246` in the first rows and
# `4910.0` later, so it is inferred as Nullable(Int64) and then fails on the first float - 130,000
# rows in, having already looked like it was working. Declaring everything as String and
# converting explicitly is immune to that, and to whatever the next column does.
neso_csv_structure() {
    local col first=1
    for col in $(head -1 "$1" | tr -d '"\r' | tr ',' ' '); do
        [ "$first" = 1 ] || printf ', '
        printf '`%s` String' "$col"; first=0
    done
}

# neso_check_mix_header <csv> - every column must be a series this loader knows, or that series'
# percentage, which is dropped. Same discipline as the demand file: a new fuel should stop the
# load rather than vanish.
neso_check_mix_header() {
    local csv="$1" col base unknown=""
    for col in $(head -1 "$csv" | tr -d '"\r' | tr ',' ' '); do
        base="${col%_perc}"
        case " DATETIME $NESO_MIX_FUELS $NESO_MIX_TOTALS $NESO_MIX_INTENSITY " in
            *" $base "*) ;;
            *) unknown="$unknown $col" ;;
        esac
    done
    [ -z "$unknown" ] || die "the generation mix has columns this loader does not know:$unknown"
}

# neso_mix_select <csv> - one row per (half hour, series), with the percentage columns dropped and
# everything else labelled by what it is.
neso_mix_select() {
    local csv="$1" col first=1
    {
        printf 'SELECT parseDateTimeBestEffortOrNull(DATETIME) AS time, series,\n'
        printf "       multiIf(series = 'CARBON_INTENSITY', 'intensity',\n"
        printf "               series IN ("
        for col in $NESO_MIX_TOTALS; do [ "$first" = 1 ] || printf ', '; printf "'%s'" "$col"; first=0; done
        printf "), 'total', 'fuel') AS kind,\n"
        printf "       if(series = 'CARBON_INTENSITY', 'gCO2/kWh', 'MW') AS unit,\n"
        printf '       toFloat32(value) AS value\n'
        printf 'FROM (\n    SELECT DATETIME, ['
        first=1
        for col in $NESO_MIX_FUELS $NESO_MIX_TOTALS $NESO_MIX_INTENSITY; do
            [ "$first" = 1 ] || printf ', '; printf "'%s'" "$col"; first=0
        done
        printf '] AS names, ['
        first=1
        for col in $NESO_MIX_FUELS $NESO_MIX_TOTALS $NESO_MIX_INTENSITY; do
            [ "$first" = 1 ] || printf ', '
            printf 'toFloat64OrNull(toString(`%s`))' "$col"; first=0
        done
        printf "] AS values\n    FROM file('%s', CSVWithNames, '%s')\n) ARRAY JOIN names AS series, values AS value\n" "$csv" "$(neso_csv_structure "$csv")"
        printf 'WHERE value IS NOT NULL AND time IS NOT NULL\n  AND toYear(time) BETWEEN 2008 AND toYear(today()) + 1\n'
    }
}

# neso_note <resource> <year> <rows> <source_rows> <bytes>
neso_note() {
    ch_query "INSERT INTO \`$DB\`.neso_loaded (resource, year, rows, source_rows, bytes)
              VALUES ('$1', $2, $3, $4, $5)" >/dev/null
}

# No partition swap, and therefore a high-water mark. neso_demand is unpartitioned, so a year
# cannot be replaced atomically - it is appended. That is fine for a finished year, which is
# fetched once and never again, but the CURRENT year's file is republished every day with another
# day of settlement periods in it, and appending the whole file daily would duplicate everything
# already loaded.
#
# So the loader asks the table what it already has and the select drops anything at or before it.
# The cost is that a restatement of an already-loaded settlement period is not picked up; NESO
# does restate, and the remedy is a reload of the year with the table dropped first. That is a
# decision rather than a guess, which is why neso_loaded records the vintage stamp.
neso_high_water() {
    ch_query "SELECT ifNull(toString(max(time)), '1970-01-01 00:00:00')
              FROM \`$DB\`.neso_demand WHERE toYear(time) = $1" 2>/dev/null || echo '1970-01-01 00:00:00'
}

# neso_load_demand <year>
neso_load_demand() {
    local year="$1" url csv rows source_rows bytes s qid
    url="$(neso_resource "$NESO_DEMAND_PACKAGE" "Historic Demand Data $year")"
    [ -n "$url" ] || { warn "$year: the package lists no demand CSV"; return 1; }
    csv="$WORK_DIR/demand-$year.csv"
    FETCH_FORCE=1 fetch "$url" "$csv" || { warn "$year: could not be downloaded"; return 1; }
    bytes="$(stat -c %s "$csv")"
    source_rows=$(( $(wc -l < "$csv") - 1 ))
    neso_check_header "$csv"

    local after; after="$(neso_high_water "$year")"
    qid="neso-demand-$year-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local neso_demand "$(neso_demand_select "$csv" "$after")"; then
        warn "$year: the insert failed"
        drop_parts_of neso_demand "$qid"; rm -f "$csv"; return 1
    fi
    rm -f "$csv"
    rows="$(inserted_rows "$qid")"
    # Cumulative, not the increment. neso_loaded is a ReplacingMergeTree keyed on
    # (resource, year), so writing what this run inserted means the row for the current year
    # ends up holding one day's worth - 960 on 2026-11-14 - while neso_demand holds the
    # 284,120 of the year so far. The monitor compares the two and had been red since January.
    # A finished year is loaded once and the two numbers coincide, which is why it took a
    # current year to show.
    #
    # Still two independent counts: the increment comes from query_log and is added to what
    # the ledger already claimed, so neither number is read from neso_demand. A reload of a
    # year with the table emptied first has to clear that year's ledger row too, or this keeps
    # counting from the old total.
    local prev
    prev="$(ch_query "SELECT ifNull(max(rows), 0) FROM \`$DB\`.neso_loaded FINAL
                      WHERE resource = 'demand' AND year = $year" 2>/dev/null || echo 0)"
    # Nothing new is the normal answer for a year already loaded, not a failure.
    if [ "${rows:-0}" = 0 ]; then
        log "demand $year: nothing newer than $after"
        neso_note demand "$year" "${prev:-0}" "$source_rows" "$bytes"
        return 0
    fi
    neso_note demand "$year" "$(( ${prev:-0} + rows ))" "$source_rows" "$bytes"
    log "demand $year: $(printf "%'d" "$rows") rows from $(printf "%'d" "$source_rows") settlement periods"
}

# neso_load_mix - the whole generation mix, one file, replaced whole.
neso_load_mix() {
    local url csv rows source_rows bytes qid
    url="$(neso_resource "$NESO_MIX_PACKAGE" "Generation Mix")"
    [ -n "$url" ] || die "the package lists no generation mix CSV"
    csv="$WORK_DIR/mix.csv"
    FETCH_FORCE=1 fetch "$url" "$csv" || die "the generation mix could not be downloaded"
    bytes="$(stat -c %s "$csv")"
    source_rows=$(( $(wc -l < "$csv") - 1 ))
    neso_check_mix_header "$csv"

    local s; s="$(create_staging neso_generation_mix)"
    qid="neso-mix-$(date -u +%s)"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(neso_mix_select "$csv")"; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -f "$csv"; die "the generation mix insert failed"
    fi
    rm -f "$csv"
    rows="$(inserted_rows "$qid")"
    [ "${rows:-0}" -gt "$((source_rows * 10))" ] || {
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "only ${rows:-0} rows from $source_rows half hours; expected about seventeen a row"; }
    replace_from_staging neso_generation_mix "$s"
    neso_note generation_mix 0 "$rows" "$source_rows" "$bytes"
    log "generation mix: $(printf "%'d" "$rows") rows from $(printf "%'d" "$source_rows") half hours"
}
