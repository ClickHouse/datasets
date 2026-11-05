# Open Power System Data, hourly time series.
# https://data.open-power-system-data.org/time_series/
#
# One CSV, 130 MB, no credentials. 50,401 hourly rows from 2014-12-31T23:00Z to 2020-09-30T23:00Z
# against 300 columns - two timestamps and 298 measurements named <country>[_<zone>]_<variable>.
#
# FROZEN. The newest package is 2020-10-06 and there will not be another: OPSD was a funded
# research project and the funding ended. The update script checks for a new package anyway,
# because that is one HTTP request a week and the alternative is finding out by accident, but it
# expects to find nothing. See opsd.sql.
#
# The column names are the schema, and they do not parse with a regex. A column is
# <CC>_<rest>, and <rest> is either a variable or a zone followed by a variable - but the zones
# are 50hertz, amprion, tennet, transnetbw (German TSOs), NORD, CSUD, SICI, BRNN and a dozen more
# (Italian bidding zones), 1 to 5 (Norwegian and Swedish zones), sem (the all-Ireland market), GBN
# and NIR and UKM (Great Britain, Northern Ireland, the UK market). Uppercase, lowercase and
# numeric, with no rule that separates a zone from a variable by shape.
#
# What does work is the other direction: the variables are a closed vocabulary of fifteen stems,
# so matching the longest one that a column ends with leaves exactly the zone in front of it. All
# 298 columns decompose that way with nothing left over, and OPSD_STEMS below is checked against
# that count at load time - a column that matches no stem fails the load rather than vanishing.

OPSD_URL="${OPSD_URL:-https://data.open-power-system-data.org/time_series/latest/time_series_60min_singleindex.csv}"
OPSD_INDEX="${OPSD_INDEX:-https://data.open-power-system-data.org/time_series/}"
# Longest first: wind_onshore_generation_actual must be tried before wind_generation_actual, or
# every onshore column would be read as a plain wind column with a zone of 'onshore'.
OPSD_STEMS="wind_offshore_generation_actual wind_onshore_generation_actual load_forecast_entsoe_transparency
load_actual_entsoe_transparency wind_offshore_capacity wind_onshore_capacity wind_offshore_profile
wind_onshore_profile solar_generation_actual wind_generation_actual price_day_ahead solar_capacity
solar_profile wind_capacity wind_profile"

# opsd_plan <csv> - "<column><TAB><country><TAB><zone><TAB><variable>" for every measurement column.
# Printed by python rather than parsed in SQL because the unpivot below is generated from it, and
# a 298-way decomposition is a thing to compute once and look at, not to bury in a CASE.
opsd_plan() {
    python3 - "$1" "$OPSD_STEMS" <<'PY'
import sys
header = open(sys.argv[1], encoding="utf-8").readline().rstrip("\n").split(",")
stems = sorted(sys.argv[2].split(), key=len, reverse=True)
bad = []
for col in header[2:]:                       # [0] utc_timestamp, [1] cet_cest_timestamp
    col = col.strip()
    if not col:
        continue
    for s in stems:
        if col.endswith("_" + s):
            head = col[: -(len(s) + 1)]
            parts = head.split("_", 1)
            print(f"{col}\t{parts[0]}\t{parts[1] if len(parts) > 1 else ''}\t{s}")
            break
    else:
        bad.append(col)
if bad:
    sys.exit("columns matching no known variable: " + ", ".join(bad[:10]))
PY
}

# opsd_select <csv> <plan tsv> - the unpivot.
#
# Two parallel arrays array-joined together: one of (country, zone, variable) tuples built from
# the plan, one of the row's own values. ClickHouse pairs them positionally, which turns 298
# columns into 298 rows without naming a column twice.
#
# Nulls are dropped rather than stored. 70% of the grid is empty - not every country reports every
# variable in every year - and a row saying "Cyprus published no offshore wind capacity in 2016"
# is not a fact anyone needs fifteen million times over.
opsd_select() {
    local csv="$1" plan="$2" meta vals structure
    meta="$(awk -F'\t' '{printf "%s(%s%s%s, %s%s%s, %s%s%s)", (NR>1 ? ", " : ""), q, $2, q, q, $3, q, q, $4, q}' q="'" "$plan")"
    vals="$(awk -F'\t' '{printf "%s`%s`", (NR>1 ? ", " : ""), $1}' "$plan")"
    # Every measurement column is read as Nullable(Float64); the two timestamp columns are strings
    # because the CET one carries an offset that ClickHouse's Date parsing would have to guess at,
    # and nothing here needs it.
    structure="utc_timestamp String, cet_cest_timestamp String, $(awk -F'\t' '{printf "%s`%s` Nullable(Float64)", (NR>1 ? ", " : ""), $1}' "$plan")"
    cat <<SQL
SELECT
    parseDateTimeBestEffort(utc_timestamp) AS time,
    m.1 AS country,
    m.2 AS zone,
    m.3 AS variable,
    v AS value
FROM file('$csv', CSVWithNames, '$structure')
ARRAY JOIN [$meta] AS m, [$vals] AS v
WHERE v IS NOT NULL
SQL
}

# opsd_select_columns <plan tsv> - the decomposition itself, so it can be checked.
opsd_select_columns() {
    local plan="$1" rows
    rows="$(awk -F'\t' '{printf "%s(%s%s%s, %s%s%s, %s%s%s, %s%s%s)", (NR>1 ? ", " : ""), q, $1, q, q, $2, q, q, $3, q, q, $4, q}' q="'" "$plan")"
    cat <<SQL
SELECT t.1 AS column, t.2 AS country, t.3 AS zone, t.4 AS variable, toUInt32(0) AS points
FROM (SELECT arrayJoin([$rows]) AS t)
SQL
}

# opsd_load <csv>
# Both tables replaced whole: the source is one frozen file, so there is nothing incremental to do
# and nothing to reconcile against a previous run.
opsd_load() {
    local csv="$1" plan="$WORK_DIR/plan.tsv" s qid rows cols
    opsd_plan "$csv" > "$plan" || die "could not decompose the column names"
    cols="$(wc -l < "$plan")"
    [ "$cols" -gt 250 ] || die "only $cols measurement columns recognised; the file has changed shape"
    log "$cols measurement columns over $(( $(wc -l < "$csv") - 1 )) hours"

    s="$(create_staging opsd)"
    qid="opsd-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(opsd_select "$csv" "$plan")" \
        --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the insert failed"; }
    rows="$(inserted_rows "$qid")"
    [ "${rows:-0}" -gt 1000000 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "only ${rows:-0} rows parsed; not replacing the table"; }
    replace_from_staging opsd "$s"

    s="$(create_staging opsd_columns)"
    ch_insert_local "$s" "$(opsd_select_columns "$plan")" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "the column table insert failed"; }
    # The point count comes from the loaded data rather than from the plan, so the two tables are
    # two counts of the same thing and the monitor can compare them.
    ch_query "INSERT INTO \`$DB\`.\`$s\` (column, country, zone, variable, points)
              SELECT c.column, c.country, c.zone, c.variable, d.n
              FROM \`$DB\`.\`$s\` AS c
              INNER JOIN (SELECT country, zone, variable, toUInt32(count()) AS n
                          FROM \`$DB\`.opsd GROUP BY country, zone, variable) AS d
                USING (country, zone, variable)" >/dev/null
    replace_from_staging opsd_columns "$s"
    log "$(printf "%'d" "$rows") rows from $cols columns"
}
