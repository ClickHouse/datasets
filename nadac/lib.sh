# NADAC - National Average Drug Acquisition Cost, every weekly list since 2013-11.
#
# https://data.medicaid.gov - public domain (https://www.usa.gov/publicdomain/label/1.0/).
#
# CMS publishes NADAC as one catalogue dataset per calendar year, "NADAC (National Average Drug
# Acquisition Cost) <year>", each with one CSV distribution on download.medicaid.gov. Each file
# is the concatenation of that year's weekly price lists, about 1.2-1.6 M rows and 110-140 MB.
# Past years are frozen (their `modified` dates are years old); the current year's CSV is
# re-issued every week under a new URL ("...-11-25-2026.csv") with the new week appended.
#
# The whole table is 17.5 M rows from 1.7 GB of CSV, which clickhouse-local reads in well under a
# minute. So there is no incremental path: when any year's `modified` changes, every year is read
# again from the local copies and the table is replaced through a staging table. Only the year
# that changed is downloaded. A replace cannot double anything, which is the point.
#
# Two traps in the source, both handled here and both checked by the monitor:
#   - THE HEADERS CHANGED. 2013-2020 and 2023 onwards say `NDC Description,NDC,NADAC_Per_Unit`,
#     2021-2022 say `"ndc_description","ndc","nadac_per_unit"`, in the same order. Reading by
#     name would match some years and fill others with defaults, so the files are read by
#     POSITION (CSV, first line skipped) and the header of every file is checked against the
#     expected sequence of names, normalised, before anything is loaded.
#   - DATES ARE MONTH FIRST, IN THREE SPELLINGS. "12/05/2013" in most files, "1/12/2022"
#     unpadded in 2022, and "11/21/2013 12:00:00 AM" for the generic's effective date in 2013,
#     2019 and 2021. parseDateTimeBestEffort reads "12/05/2013" as the 12th of May when it can -
#     measured: it moved the first list from 2013-11 to 2013-05 and the last 2026 list into
#     December. So the date part is cut at the space and parsed as Joda 'M/d/yyyy', which takes
#     one or two digits; anything else fails the load rather than becoming a wrong date.

NADAC_CATALOGUE="${NADAC_CATALOGUE:-https://data.medicaid.gov/api/1/metastore/schemas/dataset/items?show-reference-ids=false}"
NADAC_COLUMNS='ndc_description,ndc,nadac_per_unit,effective_date,pricing_unit,pharmacy_type_indicator,otc,explanation_code,classification_for_rate_setting,corresponding_generic_drug_nadac_per_unit,corresponding_generic_drug_effective_date,as_of_date'

# nadac_catalogue -> "<year>\t<dataset id>\t<modified epoch>\t<url>" per yearly dataset, sorted
nadac_catalogue() {
    curl -fsS --retry 5 --max-time 300 "$NADAC_CATALOGUE" | python3 -I -c '
import json, re, sys
from datetime import datetime
out = []
for x in json.load(sys.stdin):
    m = re.fullmatch(r"NADAC \(National Average Drug Acquisition Cost\) (\d{4})", x.get("title", ""))
    if not m:
        continue
    urls = [d["data"]["downloadURL"] for d in x.get("distribution", [])
            if d.get("data", {}).get("downloadURL", "").endswith(".csv")]
    if len(urls) != 1:
        sys.exit("dataset %s has %d CSV distributions" % (x["identifier"], len(urls)))
    mod = int(datetime.fromisoformat(x["modified"]).timestamp())
    out.append((m.group(1), x["identifier"], mod, urls[0]))
if not out:
    sys.exit("no yearly NADAC datasets in the catalogue")
for o in sorted(out):
    print("\t".join(map(str, o)))
'
}

# nadac_check_header <csv> - dies unless the file's columns are the twelve we read by position
nadac_check_header() {
    local h
    h="$(head -c 4096 "$1" | head -n 1 | tr -d '\r"' | tr 'A-Z ' 'a-z_')"
    [ "$h" = "$NADAC_COLUMNS" ] || die "$1: unexpected header: $h"
}

# nadac_select <glob> - the SELECT, for clickhouse-local, over files named <year>-<modified>.csv
nadac_select() {
    cat <<SQL
SELECT
    c2 AS ndc,
    toDate(parseDateTimeInJodaSyntax(splitByChar(' ', c12)[1], 'M/d/yyyy')) AS as_of_date,
    c1 AS ndc_description,
    toDecimal64(c3, 5) AS nadac_per_unit,
    c5 AS pricing_unit,
    toDate(parseDateTimeInJodaSyntax(splitByChar(' ', c4)[1], 'M/d/yyyy')) AS effective_date,
    c6 AS pharmacy_type_indicator,
    c7 = 'Y' AS otc,
    arrayMap(x -> toUInt8(toFloat64(trimBoth(x))), arrayFilter(x -> trimBoth(x) != '', splitByChar(',', c8))) AS explanation_codes,
    c9 AS classification_for_rate_setting,
    toDecimal64OrNull(c10, 5) AS corresponding_generic_nadac_per_unit,
    if(c11 = '', NULL, toDate(parseDateTimeInJodaSyntax(splitByChar(' ', c11)[1], 'M/d/yyyy'))) AS corresponding_generic_effective_date,
    toUInt16(extract(_file, '^([0-9]{4})-')) AS source_year
FROM file('$1', CSV,
    'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String,
     c7 String, c8 String, c9 String, c10 String, c11 String, c12 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# nadac_run [force] - fetch what changed, rebuild if anything did, record the build
nadac_run() {
    local force="${1:-0}" cat src year id mod url f changed=0 staging qid staged rows now
    cat="$WORK_DIR/catalogue.tsv"
    nadac_catalogue > "$cat.tmp" || die "could not read the data.medicaid.gov catalogue"
    mv "$cat.tmp" "$cat"
    log "$(wc -l < "$cat") yearly NADAC datasets in the catalogue"
    # Every year from 2013 to last year must be there; the current year may not exist yet in
    # the first week of January.
    for ((year = 2013; year < $(date -u +%Y); year++)); do
        cut -f1 "$cat" | grep -qx "$year" || die "the catalogue has no NADAC dataset for $year"
    done

    # Its own directory, holding nothing but downloads; nothing is run from inside it.
    src="$WORK_DIR/src"
    mkdir -p "$src"
    while IFS=$'\t' read -r year id mod url; do
        f="$src/$year-$mod.csv"
        if [ ! -s "$f" ]; then
            log "$year: fetching $url"
            curl -fsS --retry 5 --retry-all-errors --max-time 3600 -o "$f.part" "$url" \
                || die "$year: download failed"
            mv "$f.part" "$f"
            changed=1
        fi
        nadac_check_header "$f"
        # Older copies of the same year (last week's file) go, so the glob reads one per year.
        find "$src" -name "$year-*.csv" ! -name "$year-$mod.csv" -delete
    done < "$cat"
    # A year that left the catalogue would otherwise linger in the glob.
    for f in "$src"/*.csv; do
        year="$(basename "$f" | cut -d- -f1)"
        cut -f1 "$cat" | grep -qx "$year" || { warn "$year is no longer in the catalogue; dropping it"; rm -f "$f"; changed=1; }
    done

    if [ "$changed" = 0 ] && [ "$force" != 1 ] && \
       [ "$(ch_query "SELECT count() FROM \`$DB\`.nadac_files")" != 0 ]; then
        log "nothing changed in the catalogue"
        return 0
    fi

    staging="$(create_staging nadac)"
    now="$(date -u +%s)"
    qid="nadac-build-$now"
    INSERT_QUERY_ID="$qid" ch_insert_local "$staging" "$(nadac_select "$src/*.csv")"
    staged="$(inserted_rows "$qid")"
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$staging\`")"
    [ "$rows" = "$staged" ] || die "staged $rows rows but the insert reports $staged"
    # 17.5 M on 2026-11-27, and every year adds over a million; the list has never shrunk.
    [ "$rows" -ge "${NADAC_MIN_ROWS:-17000000}" ] || die "only $rows rows staged; refusing to replace the table"
    [ "$(ch_query "SELECT count() = uniqExact(ndc, as_of_date) FROM \`$DB\`.\`$staging\`")" = 1 ] \
        || die "staging repeats (ndc, as_of_date); a year's file overlaps another"

    # Per-year counts for the ledger, taken before the swap moves the parts away.
    ch_query "SELECT source_year, count() FROM \`$DB\`.\`$staging\` GROUP BY source_year" > "$WORK_DIR/counts.tsv"
    replace_from_staging nadac "$staging"

    {
        while IFS=$'\t' read -r year id mod url; do
            f="$src/$year-$mod.csv"
            printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$year" "$id" "$url" "$(date -u -d "@$mod" '+%F %T')" "$(stat -c %s "$f")" \
                "$(awk -F'\t' -v y="$year" '$1 == y {print $2}' "$WORK_DIR/counts.tsv" | grep . || echo 0)" "$(date -u -d "@$now" '+%F %T')"
        done < "$cat"
    } > "$WORK_DIR/ledger.tsv"
    ch --query "INSERT INTO \`$DB\`.nadac_files (year, dataset_id, url, modified, bytes, rows, loaded_at) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv"
    log "loaded $(printf "%'d" "$rows") weekly prices from $(wc -l < "$cat") yearly files"
}
