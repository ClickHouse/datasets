# Shared by mbta_gtfs/populate and mbta_gtfs/monitor. Source after lib/common.sh and dataset_init.
#
# The MBTA LAMP team publishes every GTFS schedule the MBTA has issued since 2009 as one parquet file
# per GTFS file per year: https://performancedata.mbta.com/lamp/gtfs_archive/<year>/<file>.parquet.
# A record appears once per span of service dates over which it did not change (gtfs_active_date,
# gtfs_end_date), not once per schedule version, and a span that crosses New Year is cut in two, one
# piece per year's file - the years do not overlap, so loading every year as it stands is correct.
#
# The bucket refuses listing (403), and so does a missing object, so the files are found by asking
# for every name below in every year. These are all the tables of the LAMP SQLite copies of 2012 and
# 2025, which is every name the archive had on 2026-11-26. A name LAMP adds later is not picked up
# by itself; the monitor asks for the GTFS names this list lacks and fails if one appears.

MBTA_GTFS_BASE="https://performancedata.mbta.com/lamp/gtfs_archive"
MBTA_GTFS_FILES="agency areas calendar calendar_attributes calendar_dates checkpoints directions facilities
facilities_properties facilities_properties_definitions fare_leg_rules fare_media fare_products fare_transfer_rules
feed_info levels lines linked_datasets multi_route_trips pathways route_patterns routes shapes stop_areas stop_times
stops timeframes transfers trips trips_properties trips_properties_definitions"
MBTA_GTFS_FIRST_YEAR=2009

# mbta_gtfs_survey <out.tsv>
# One line per archive file that exists: file, year, url, etag, last_modified (unix), size.
# Anything other than a 200 or the 403 a missing object returns stops the run, so a refusing or
# failing server can never look like a year that does not exist.
mbta_gtfs_survey() {
    local out="$1" f y url hdr code last_year dir
    last_year=$(( $(date -u +%Y) + 1 ))
    dir="$(mktemp -d)"
    # ~600 requests; one at a time they take four minutes.
    for f in $MBTA_GTFS_FILES; do
        for y in $(seq "$MBTA_GTFS_FIRST_YEAR" "$last_year"); do echo "$f $y"; done
    done | xargs -P 16 -n 2 sh -c 'curl -sSI --retry 5 --retry-all-errors --max-time 60 "$0/$3/$2.parquet" > "$1/$2.$3" 2>&1 || echo FAILED >> "$1/$2.$3"' \
        "$MBTA_GTFS_BASE" "$dir" || true
    : > "$out"
    for f in $MBTA_GTFS_FILES; do
        for y in $(seq "$MBTA_GTFS_FIRST_YEAR" "$last_year"); do
            url="$MBTA_GTFS_BASE/$y/$f.parquet"
            hdr="$(tr -d '\r' < "$dir/$f.$y" 2>/dev/null)"
            grep -q '^FAILED$' <<<"$hdr" && { rm -rf "$dir"; die "HEAD $url failed: $(head -1 <<<"$hdr")"; }
            code="$(awk 'NR == 1 {print $2}' <<<"$hdr")"
            case "$code" in
                200) ;;
                403|404) continue ;;
                *) rm -rf "$dir"; die "HEAD $url returned ${code:-nothing}" ;;
            esac
            printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$f" "$y" "$url" \
                "$(awk -F': ' 'tolower($1) == "etag" {gsub(/"/, "", $2); print $2}' <<<"$hdr")" \
                "$(date -u -d "$(awk -F': ' 'tolower($1) == "last-modified" {print $2}' <<<"$hdr")" +%s)" \
                "$(awk -F': ' 'tolower($1) == "content-length" {print $2}' <<<"$hdr")" >> "$out"
        done
    done
    rm -rf "$dir"
}

# mbta_gtfs_select <table>
# The SELECT list that turns the parquet columns into the table's, derived from the table's own types:
# YYYYMMDD integers become dates through a strict parse, Int64 narrows with accurateCast (an overflow
# fails rather than wraps), a NULL string is the empty string (GTFS has no other kind of missing
# string), and a NULL in a non-Nullable key column fails the load instead of becoming 0.
mbta_gtfs_select() {
    ch_query "
        SELECT arrayStringConcat(arrayMap(x -> x.2, arraySort(groupArray((position, expr)))), ', ') FROM (
            SELECT position, multiIf(
                name = 'archive_year', 'toUInt16(extract(_path, ''/([0-9]{4})/[^/]+\$''))',
                type = 'Date', format('toDate(parseDateTime(toString(accurateCast({0}, ''Int32'')), ''%Y%m%d'', ''UTC''))', name),
                type = 'Nullable(Date)', format('if({0} IS NULL, NULL, toDate(parseDateTime(toString({0}), ''%Y%m%d'', ''UTC'')))', name),
                type LIKE '%String%', format('ifNull({0}, '''')', name),
                type LIKE '%Int%', format('accurateCast({0}, ''{1}'')', name, type),
                type = 'Float64', format('accurateCast({0}, ''Float64'')', name),
                name) AS expr
            FROM system.columns WHERE database = '$DB' AND table = '$1') FORMAT TSVRaw"
}

# mbta_gtfs_load <file> <survey.tsv> [<years to fetch, comma-separated>]
# Rebuilds mbta_gtfs_<file> in a staging table and swaps it in. The years named are read from the
# archive; every other year is carried over from the table as it stands, so the nightly run reads
# only the current year (LAMP leaves past years alone) instead of 1.6 GB, and writes only its rows.
# A kept year is trusted only while the table holds exactly the rows its ledger entry records;
# otherwise every year is fetched.
# Each year's row count is checked before the swap - fetched years against the parquet metadata,
# kept ones against the ledger - and the ledger is written only after it.
mbta_gtfs_load() {
    local f="$1" survey="$2" t="mbta_gtfs_$1" years fetch keep="" keep_re glob s cols select want got y ledger table fetched
    years="$(awk -F'\t' -v f="$f" '$1 == f {print $2}' "$survey" | sort -n | paste -sd,)"
    [ -n "$years" ] || die "$f: no archive year has it"
    fetch="${3:-$years}"
    ledger="$(ch_query "SELECT archive_year, rows FROM \`$DB\`.mbta_gtfs_files FINAL WHERE file = '$f' ORDER BY archive_year FORMAT TSV")"
    table="$(ch_query "SELECT archive_year, count() FROM \`$DB\`.\`$t\` GROUP BY archive_year ORDER BY archive_year FORMAT TSV")"
    if [ "$fetch" != "$years" ]; then
        keep="$(tr ',' '\n' <<<"$years" | grep -vxFf <(tr ',' '\n' <<<"$fetch") | paste -sd,)"
        keep_re="^($(tr ',' '|' <<<"$keep"))"$'\t'
        if [ "$(grep -E "$keep_re" <<<"$ledger")" != "$(grep -E "$keep_re" <<<"$table")" ]; then
            warn "$f: the table does not hold what the ledger records; fetching every year"
            fetch="$years"; keep=""
        fi
    fi
    # A brace pattern of one element, {2026}, is not expanded but requested as it stands.
    case "$fetch" in *,*) glob="$MBTA_GTFS_BASE/{$fetch}/$f.parquet" ;; *) glob="$MBTA_GTFS_BASE/$fetch/$f.parquet" ;; esac

    # Every year must have exactly the columns of the table: a column LAMP adds would otherwise be
    # dropped without a word, and one it removes would fail obscurely in the middle of the insert.
    cols="$(ch_query "SELECT name FROM system.columns WHERE database = '$DB' AND table = '$t' AND name != 'archive_year'" | LC_ALL=C sort | paste -sd,)"
    for y in ${fetch//,/ }; do
        got="$(ch_query "DESCRIBE url('$MBTA_GTFS_BASE/$y/$f.parquet', Parquet)" | cut -f1 | LC_ALL=C sort | paste -sd,)"
        [ "$got" = "$cols" ] || die "$f $y: the parquet columns are not the table's: parquet [$got], table [$cols]"
    done

    fetched="$(ch_query "SELECT toUInt16(extract(_path, '/([0-9]{4})/[^/]+\$')) y, count() FROM url('$glob', Parquet) GROUP BY y ORDER BY y FORMAT TSV")"
    want="$( { printf '%s\n' "$fetched"; [ -z "$keep" ] || grep -E "$keep_re" <<<"$ledger"; } | sort -n)"
    select="$(mbta_gtfs_select "$t")"
    s="$(create_staging "$t")"
    if [ -n "$keep" ]; then
        # Not INSERT ... SELECT of the kept years: that rewrites them row by row, 992 seconds for the
        # 214 million kept rows of stop_times against 65 to fetch the year that changed. Cloning the
        # parts is a server-side copy per file, and a lightweight delete only writes a mask, which the
        # compaction before the swap then applies - so the _row_exists column it leaves on a part
        # never reaches the published table. Nothing else writes to the staging table meanwhile.
        ch_query "ALTER TABLE \`$DB\`.\`$s\` REPLACE PARTITION ID 'all' FROM \`$DB\`.\`$t\`"
        ch_query "DELETE FROM \`$DB\`.\`$s\` WHERE archive_year NOT IN ($keep)" --mutations_sync 2
    fi
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT $select FROM url('$glob', Parquet)"
    got="$(ch_query "SELECT archive_year, count() FROM \`$DB\`.\`$s\` GROUP BY archive_year ORDER BY archive_year FORMAT TSV")"
    [ "$got" = "$want" ] || die "$f: rows per year loaded [$(tr '\n\t' ' =' <<<"$got")] differ from the source [$(tr '\n\t' ' =' <<<"$want")]"
    replace_from_staging "$t" "$s"

    awk -F'\t' -v f="$f" 'NR == FNR {rows[$1] = $2; next} $1 == f && ($2 in rows) {print $0 "\t" rows[$2]}' <(printf '%s\n' "$fetched") "$survey" \
        | ch --query "INSERT INTO \`$DB\`.mbta_gtfs_files (file, archive_year, url, etag, last_modified, size, rows) FORMAT TSV"
    log "$t: $(awk '{s += $2} END {print s}' <<<"$want") rows; fetched $fetch${keep:+, kept $keep}"
}
