# US Electric System Operating Data, Form EIA-930.
# https://www.eia.gov/opendata/bulk/ -- EBA.zip, listed in manifest.txt
#
# One zip, 665 MB, 4.39 GB of JSON Lines inside, no API key and no registration. EIA's v2 API wants
# a key for per-series requests; the bulk file does not, and it is the whole dataset in one object.
# Measured 2026-10-17: downloaded in 15 seconds at 45 MB/s, and the copy on the server was stamped
# the previous evening, so it is live rather than an archive.
#
# THE SHAPE OF THE FILE. One line per series, and the line carries its own data:
#
#   {"series_id":"EBA.BANC-ALL.NG.SUN.H", "name":"Net generation from solar for …",
#    "units":"megawatthours", "start":"20190101T00", "end":"20261016T06",
#    "data":[["20261016T06","0"],["20261016T05","0"], …]}
#
# 3,074 series, 156 million points - of which half are the HL duplicates described in eia930.sql,
# leaving 1,537 series and 78,214,465 rows. The longest single line holds 68,269 points, so this is
# read as JSONEachRow with `data Array(Array(String))` and exploded with arrayJoin rather than
# streamed as text.
#
# Both the timestamp and the value are strings in the source, including the numbers. The value is
# non-integral 2.8% of the time (the CO2 series), which is why it lands in a Float64 rather than
# the Int64 that the megawatthour series alone would suggest.

EIA930_URL="${EIA930_URL:-https://www.eia.gov/opendata/bulk/EBA.zip}"
EIA930_MANIFEST="${EIA930_MANIFEST:-https://www.eia.gov/opendata/bulk/manifest.txt}"

# eia930_structure - the fields this loader reads. Declared rather than inferred: JSONEachRow
# schema inference on a 4.4 GB file would read all of it to decide, and would get `data` wrong the
# moment a series had only integer-looking values.
EIA930_STRUCTURE='series_id String, name String, units String, start String, end String, last_updated String, data Array(Array(String))'

# eia930_fetch <dest> - the bulk zip, and its stated last-modified date.
eia930_fetch() {
    local dest="$1"
    log "downloading $EIA930_URL"
    fetch "$EIA930_URL" "$dest"
    log "$(numfmt --to=iec "$(stat -c %s "$dest")") on disk"
}

# eia930_release <manifest json> - what EIA says about EBA's last update, used as the snapshot
# stamp so that a re-run of the same release is a no-op.
eia930_release() {
    python3 -c "
import json, sys
m = json.load(open(sys.argv[1]))['dataset']['EBA']
print(m.get('last_updated', '')[:10])" "$1"
}

# The decomposition of the series id. Four shapes, and the second field means something different
# in three of them - see eia930.sql. Written once here and used by both the fact and the series
# table, so the two cannot disagree about what a series is.
#
#   EBA.PJM-BC.D.H          -> ba=PJM  subregion=BC  measure=D
#   EBA.CISO-ALL.NG.SUN.H   -> ba=CISO measure=NG    fuel=SUN
#   EBA.TEC-FPC.ID.H        -> ba=TEC  counterparty=FPC measure=ID
#   EBA.CPLW.CO2.EM.OIL.H   -> ba=CPLW measure=CO2   fuel=OIL
eia930_id_columns() {
    cat <<'SQL'
    splitByChar('.', series_id) AS p,
    splitByChar('-', p[2]) AS loc,
    loc[1] AS ba,
    -- EIA puts balancing authorities, its own thirteen regions and the whole Lower 48 in the same
    -- field, with nothing in the series id to tell them apart. They overlap completely - MIDA is
    -- PJM, TEX is ERCO, US48 is everything - so a sum over the table without this filter counts
    -- the same megawatthour three times. The list is closed and short; it is written out rather
    -- than inferred because there is nothing in the data to infer it from.
    multiIf(ba = 'US48', 'country',
            ba IN ('CAL','CAR','CENT','FLA','MIDA','MIDW','NE','NW','NY','SE','SW','TEN','TEX'), 'region',
            'ba') AS scope,
    p[3] AS measure,
    -- The CO2 series put 'EM' in field 4 and the fuel in field 5; everything else that has a fuel
    -- puts it in field 4. Taking the last field before the frequency suffix handles both without
    -- a special case for the two-level CO2 ids.
    if(measure = 'CO2', p[length(p) - 1], if(length(p) >= 5, p[4], '')) AS fuel,
    if(measure = 'ID', '', if(length(loc) > 1 AND loc[2] != 'ALL', loc[2], '')) AS subregion,
    if(measure = 'ID' AND length(loc) > 1, loc[2], '') AS counterparty
SQL
}

# eia930_select_facts <file> - one row per data point, UTC series only.
#
# The timestamp is YYYYMMDDTHH with no separators and no offset. parseDateTimeBestEffort reads it,
# but it returns a DateTime32 and DateTime32 saturates, so a corrupt year would arrive as a
# plausible date in 2106 rather than as an error - the same trap that cost this repository a
# 59-row correction in rir_delegations. Building the DateTime from the fixed offsets is exact and
# just as cheap, and anything that is not eleven characters of digits is dropped rather than
# guessed at.
eia930_select_facts() {
    cat <<SQL
WITH
$(eia930_id_columns),
    arrayJoin(data) AS d,
    d[1] AS ts,
    makeDateTime(toUInt16OrZero(substring(ts, 1, 4)), toUInt8OrZero(substring(ts, 5, 2)),
                 toUInt8OrZero(substring(ts, 7, 2)), toUInt8OrZero(substring(ts, 10, 2)), 0, 0, 'UTC') AS t
SELECT
    t AS time,
    ba, scope, measure, fuel, subregion, counterparty,
    -- '' is EIA publishing a gap, and a gap is not a zero. toFloat64OrNull keeps the two apart.
    toFloat64OrNull(d[2]) AS value
FROM file('$1', JSONEachRow, '$EIA930_STRUCTURE')
WHERE p[length(p)] = 'H'
  AND match(ts, '^[0-9]{8}T[0-9]{2}\$')
  AND toYear(t) BETWEEN 2000 AND toYear(today()) + 1
SQL
}

# eia930_select_series <file> - one row per UTC series.
eia930_select_series() {
    cat <<SQL
WITH
$(eia930_id_columns)
SELECT
    series_id, name, units, ba, scope, measure, fuel, subregion, counterparty,
    parseDateTimeBestEffortOrZero(start) AS period_start,
    parseDateTimeBestEffortOrZero(end) AS period_end,
    toUInt32(length(data)) AS points,
    last_updated
FROM file('$1', JSONEachRow, '$EIA930_STRUCTURE')
WHERE p[length(p)] = 'H'
SQL
}

# eia930_load <zip> <release date>
# Both tables are replaced whole. The bulk file is a complete snapshot - every series carries its
# entire history on one line - so there is nothing incremental to do and nothing to reconcile
# against a previous run: a new file simply supersedes the old one.
eia930_load() {
    local zip="$1" release="$2" dir="$WORK_DIR/eba" txt rows series
    rm -rf "$dir"; mkdir -p "$dir"
    unzip -o -q "$zip" -d "$dir" || die "the bulk file did not unzip"
    txt="$dir/EBA.txt"
    [ -s "$txt" ] || die "EBA.txt is missing from the archive"
    log "$(numfmt --to=iec "$(stat -c %s "$txt")") of JSON Lines, $(wc -l < "$txt") series"

    local s qid
    s="$(create_staging eia930)"
    qid="eia930-facts-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(eia930_select_facts "$txt")" \
        --max_memory_usage 30000000000 --max_threads 8 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; die "the fact insert failed"; }
    rows="$(inserted_rows "$qid")"
    [ "${rows:-0}" -gt 50000000 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; die "only ${rows:-0} rows parsed; not replacing the table"; }
    replace_from_staging eia930 "$s"

    s="$(create_staging eia930_series)"
    qid="eia930-series-$(date -u +%s)"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$(eia930_select_series "$txt")" \
        --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; die "the series insert failed"; }
    series="$(inserted_rows "$qid")"
    [ "${series:-0}" -gt 1000 ] || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; rm -rf "$dir"; die "only ${series:-0} series parsed"; }
    replace_from_staging eia930_series "$s"

    rm -rf "$dir"
    log "$release: $(printf "%'d" "$rows") rows across $(printf "%'d" "$series") series"
}
