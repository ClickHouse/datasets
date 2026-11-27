# WFP food prices, from the Humanitarian Data Exchange.
#
# https://data.humdata.org/dataset/global-wfp-food-prices - CC BY 3.0 IGO, see LICENSE-wfp.txt.
#
# The dataset is a CKAN package. Its resources are one global CSV of prices per year
# (wfp_food_prices_global_1990.csv ... _2026.csv, 4.7 M rows and 590 MB together) and three
# reference lists: markets, commodities, currencies. WFP regenerates them automatically from its
# own database - the recent years every week, the old ones every few weeks - so any year can be
# revised and none is safe to treat as final.
#
# The whole thing is small enough to rebuild: when any resource's last_modified changes, that
# file is downloaded, and every table is rebuilt from the local copies through a staging table
# and swapped in. A replace cannot double-count; nothing here appends.
#
# The package page itself answers 403 to scripts, but the CKAN API does not:
#   https://data.humdata.org/api/3/action/package_show?id=global-wfp-food-prices
#
# The files are read by POSITION, with their header checked against the expected one first:
# CSVWithNames would fill any renamed column with defaults rather than fail.

WFP_PACKAGE="${WFP_PACKAGE:-https://data.humdata.org/api/3/action/package_show?id=global-wfp-food-prices}"
WFP_PRICES_HEADER='countryiso3,date,admin1,admin2,market,market_id,latitude,longitude,category,commodity,commodity_id,unit,priceflag,pricetype,currency,price,usdprice'
WFP_MARKETS_HEADER='market_id,market,countryiso3,admin1,admin2,latitude,longitude'
WFP_COMMODITIES_HEADER='commodity_id,category,commodity'
WFP_CURRENCIES_HEADER='code,name'

# wfp_resources -> "<file>\t<resource id>\t<last_modified epoch>\t<url>" per CSV resource
wfp_resources() {
    curl -fsS --retry 5 --retry-all-errors --max-time 300 "$WFP_PACKAGE" | python3 -I -c '
import json, sys, os
from datetime import datetime, timezone
d = json.load(sys.stdin)
if not d.get("success"):
    sys.exit("HDX said: %s" % d.get("error"))
for r in d["result"]["resources"]:
    url = r["url"]
    name = os.path.basename(url)
    if not name.endswith(".csv"):
        continue
    lm = r.get("last_modified") or r.get("metadata_modified")
    t = datetime.fromisoformat(lm).replace(tzinfo=timezone.utc)
    print("%s\t%s\t%d\t%s" % (name, r["id"], int(t.timestamp()), url))
'
}

# wfp_check_header <csv> <expected>
wfp_check_header() {
    local h
    h="$(head -c 4096 "$1" | head -n 1 | tr -d '\r"\357\273\277')"
    [ "$h" = "$2" ] || die "$(basename "$1"): unexpected header: $h"
}

# The SELECTs, for clickhouse-local. $1 is the directory of current files.
wfp_prices_select() {
    cat <<SQL
SELECT
    c1 AS country_iso3,
    toUInt32(c11) AS commodity_id,
    toUInt32(c6) AS market_id,
    toDate(c2) AS date,
    c10 AS commodity,
    c9 AS category,
    c12 AS unit,
    c14 AS price_type,
    c13 AS price_flag,
    c15 AS currency,
    toFloat64(c16) AS price,
    toFloat64OrNull(c17) AS usd_price,
    c5 AS market,
    c3 AS admin1,
    c4 AS admin2,
    toFloat64OrNull(c7) AS latitude,
    toFloat64OrNull(c8) AS longitude
FROM file('$1/wfp_food_prices_global_*.csv', CSV,
    'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String, c8 String,
     c9 String, c10 String, c11 String, c12 String, c13 String, c14 String, c15 String,
     c16 String, c17 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}
wfp_markets_select() {
    cat <<SQL
SELECT toUInt32(c1) AS market_id, c2 AS market, c3 AS country_iso3, c4 AS admin1, c5 AS admin2,
       toFloat64OrNull(c6) AS latitude, toFloat64OrNull(c7) AS longitude
FROM file('$1/wfp_markets_global.csv', CSV,
    'c1 String, c2 String, c3 String, c4 String, c5 String, c6 String, c7 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}
wfp_commodities_select() {
    cat <<SQL
SELECT toUInt32(c1) AS commodity_id, c2 AS category, c3 AS commodity
FROM file('$1/wfp_commodities_global.csv', CSV, 'c1 String, c2 String, c3 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}
wfp_currencies_select() {
    cat <<SQL
SELECT c1 AS code, c2 AS name
FROM file('$1/wfp_currencies_global.csv', CSV, 'c1 String, c2 String')
SETTINGS input_format_csv_skip_first_lines = 1
SQL
}

# wfp_stage <table> <select function> <dir> <min rows> -> prints the staging table's name
wfp_stage() {
    local t="$1" fn="$2" dir="$3" min="$4" s qid n
    s="$(create_staging "$t")"
    qid="$t-build-$WFP_BUILD"
    INSERT_QUERY_ID="$qid" ch_insert_local "$s" "$("$fn" "$dir")" >&2
    n="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    [ "$n" = "$(inserted_rows "$qid")" ] || die "$t: staged $n rows but the insert reports otherwise"
    [ "$n" -ge "$min" ] || die "$t: only $n rows staged (expected at least $min); refusing to replace"
    echo "$s"
}

# wfp_run [force]
wfp_run() {
    local force="${1:-0}" res src name id lm url f changed=0 year
    local sp sm sc su
    res="$WORK_DIR/resources.tsv"
    wfp_resources > "$res.tmp" || die "could not read the HDX package"
    mv "$res.tmp" "$res"
    for name in wfp_markets_global.csv wfp_commodities_global.csv wfp_currencies_global.csv; do
        cut -f1 "$res" | grep -qx "$name" || die "the package has no $name"
    done
    # Every year since 1990 up to last year; the current year may be missing in early January.
    for ((year = 1990; year < $(date -u +%Y); year++)); do
        cut -f1 "$res" | grep -qx "wfp_food_prices_global_$year.csv" \
            || die "the package has no prices for $year"
    done
    log "$(wc -l < "$res") CSV resources in the package"

    # Downloads are kept as <last_modified>/<file> so a changed file is a new path; the current
    # set is hard-linked into cur/, which is all the SELECTs read. Nothing is run from here.
    src="$WORK_DIR/src"
    mkdir -p "$src"
    rm -rf "$src/cur"; mkdir -p "$src/cur"
    while IFS=$'\t' read -r name id lm url; do
        f="$src/$lm/$name"
        if [ ! -s "$f" ]; then
            mkdir -p "$src/$lm"
            curl -fsSL --retry 5 --retry-all-errors --max-time 3600 -o "$f.part" "$url" \
                || die "$name: download failed"
            mv "$f.part" "$f"
            changed=1
        fi
        case "$name" in
            wfp_food_prices_global_*) wfp_check_header "$f" "$WFP_PRICES_HEADER" ;;
            wfp_markets_global.csv) wfp_check_header "$f" "$WFP_MARKETS_HEADER" ;;
            wfp_commodities_global.csv) wfp_check_header "$f" "$WFP_COMMODITIES_HEADER" ;;
            wfp_currencies_global.csv) wfp_check_header "$f" "$WFP_CURRENCIES_HEADER" ;;
        esac
        ln "$f" "$src/cur/$name"
    done < "$res"
    # Old versions: anything not linked from cur/ now.
    # No -prune: with -delete GNU find ignores it, warns, and exits 1, which set -e turns into a
    # failed load. Not needed either - cur/ holds second links, so its files never have -links 1.
    find "$src" -type f -links 1 -delete
    find "$src" -mindepth 1 -type d -empty -delete

    if [ "$changed" = 0 ] && [ "$force" != 1 ] && \
       [ "$(ch_query "SELECT count() FROM \`$DB\`.wfp_food_prices_files")" != 0 ]; then
        log "nothing changed on HDX"
        return 0
    fi

    WFP_BUILD="$(date -u +%s)"
    # 4.7 M prices, 11,570 markets, 1,218 commodities, 128 currencies on 2026-11-27.
    sp="$(wfp_stage wfp_food_prices wfp_prices_select "$src/cur" "${WFP_MIN_ROWS:-4500000}")"
    sm="$(wfp_stage wfp_food_prices_markets wfp_markets_select "$src/cur" 10000)"
    sc="$(wfp_stage wfp_food_prices_commodities wfp_commodities_select "$src/cur" 1000)"
    su="$(wfp_stage wfp_food_prices_currencies wfp_currencies_select "$src/cur" 100)"

    # The checks that make the four a consistent set, before any of them is swapped in.
    [ "$(ch_query "SELECT count() = uniqExact(market_id, commodity_id, unit, price_type, currency, date)
                   FROM \`$DB\`.\`$sp\`")" = 1 ] \
        || die "staged prices repeat a (market, commodity, unit, type, currency, month)"
    [ "$(ch_query "SELECT count() FROM \`$DB\`.\`$sp\`
                   WHERE market_id NOT IN (SELECT market_id FROM \`$DB\`.\`$sm\`)
                      OR commodity_id NOT IN (SELECT commodity_id FROM \`$DB\`.\`$sc\`)")" = 0 ] \
        || die "staged prices name markets or commodities the lists do not have"

    ch_query "SELECT concat('wfp_food_prices_global_', toString(toYear(date)), '.csv'), count()
              FROM \`$DB\`.\`$sp\` GROUP BY 1" > "$WORK_DIR/counts.tsv"
    for t in wfp_food_prices_markets wfp_food_prices_commodities wfp_food_prices_currencies; do
        printf '%s\t%s\n' "${t#wfp_food_prices_}" "$(ch_query "SELECT count() FROM \`$DB\`.\`${t}_staging\`")"
    done | sed -E 's/^(markets|commodities|currencies)\t/wfp_\1_global.csv\t/' >> "$WORK_DIR/counts.tsv"

    replace_from_staging wfp_food_prices "$sp"
    replace_from_staging wfp_food_prices_markets "$sm"
    replace_from_staging wfp_food_prices_commodities "$sc"
    replace_from_staging wfp_food_prices_currencies "$su"

    while IFS=$'\t' read -r name id lm url; do
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$id" "$url" "$(date -u -d "@$lm" '+%F %T')" \
            "$(stat -c %s "$src/cur/$name")" \
            "$(awk -F'\t' -v n="$name" '$1 == n {print $2}' "$WORK_DIR/counts.tsv" | grep . || echo 0)" \
            "$(date -u -d "@$WFP_BUILD" '+%F %T')"
    done < "$res" > "$WORK_DIR/ledger.tsv"
    ch --query "INSERT INTO \`$DB\`.wfp_food_prices_files
                (file, resource_id, url, last_modified, bytes, rows, loaded_at) FORMAT TabSeparated" \
        < "$WORK_DIR/ledger.tsv"
    log "loaded $(printf "%'d" "$(table_rows wfp_food_prices)") prices from $(wc -l < "$res") files"
}
