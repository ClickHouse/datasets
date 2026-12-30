# SMARD, the electricity market data platform of Bundesnetzagentur. https://www.smard.de/en
#
# The site's download form is one POST that returns a CSV of any series of one category and region
# over any period, provided the server finishes within a minute: a quarter of a year takes two to
# ten seconds, a year of forty series does not finish. So a unit of work is a quarter of one region,
# eight requests. fetch.py makes them and checks every row; this file decides what to ask for.
#
# NOTHING HERE CAN DUPLICATE. smard_insert compares a download with the table and inserts only the
# values that are new or different, so a unit can be loaded any number of times, interrupted
# anywhere, and a revision by the source is one new row rather than a rewritten quarter.
#
# Two requests at a time with half a second between them; it is a public authority's free service.

SMARD_REGIONS="${SMARD_REGIONS:-DE,AT,LU,DE-LU,DE-AT-LU,50Hertz,Amprion,TenneT,TransnetBW,APG,Creos}"
SMARD_JOBS="${SMARD_JOBS:-2}"
SMARD_FROM="${SMARD_FROM:-2015-01-01}"          # the first day SMARD has; a quarter start

smard_day() { TZ=Europe/Berlin date -d "${1:-today}" +%F; }

# smard_quarters [<from>] - "<from> <to>" of every quarter up to now; the last one ends in three
# days, which is as far as the day-ahead forecasts reach.
smard_quarters() {
    local d="${1:-$SMARD_FROM}" next horizon
    horizon="$(smard_day '3 days')"
    while [[ "$d" < "$horizon" ]]; do
        next="$(date -u -d "$d + 3 months" +%F)"
        [[ "$next" < "$horizon" ]] || next="$horizon"
        echo "$d $next"
        d="$(date -u -d "$d + 3 months" +%F)"
    done
}

# The first day of the quarter before the current one.
smard_previous_quarter() {
    local y m; y="$(TZ=Europe/Berlin date +%Y)"; m="$(TZ=Europe/Berlin date +%-m)"
    date -u -d "$y-$(printf '%02d' $(( (m - 1) / 3 * 3 + 1 )))-01 - 3 months" +%F
}

# smard_insert <table> <rows.tsv> - insert what the table does not already say.
smard_insert() {
    local table="$1" file="$2" key time type cols
    [ -s "$file" ] || return 0
    case "$table" in
        smard)          time=time;  type=DateTime; cols="category, region, series, partner" ;;
        smard_capacity) time=year;  type=Date;     cols="region, series" ;;
        smard_costs)    time=month; type=Date;     cols="region, series" ;;
        *) die "unknown table $table" ;;
    esac
    key="$cols, $time"
    # The bounds of the file, so that the comparison reads this period and not the whole table.
    local regions from to
    regions="$(cut -f1 "$file" | sort -u | sed "s/.*/'&'/" | paste -sd,)"
    read -r from to < <(cut -f6 "$file" | sort -u | sed -n '1p;$p' | paste -sd' ')
    [ "$type" = DateTime ] || { from="'$from'"; to="'$to'"; }
    ch --query "
        INSERT INTO \`$DB\`.\`$table\` (region, scope, $( [ "$table" = smard ] && echo 'category, ' )series, $( [ "$table" = smard ] && echo 'partner, ' )$time, value)
        SELECT region, scope, $( [ "$table" = smard ] && echo 'category, ' )series, $( [ "$table" = smard ] && echo 'partner, ' )$time, n.value
        FROM input('region String, scope String, category String, series String, partner String, $time $type, value Float64') AS n
        LEFT JOIN (
            SELECT $key, value, 1 AS found FROM \`$DB\`.\`$table\` FINAL
            WHERE region IN ($regions) AND $time BETWEEN $from AND $to
        ) AS o USING ($key)
        WHERE o.found = 0 OR o.value != n.value
        SETTINGS join_use_nulls = 0, max_insert_threads = 1
        FORMAT TSV" < "$file"
}

# smard_unit <table> <region> <from> <to> - load one unit and record it. Safe to repeat.
smard_unit() {
    local tag="$1-$2-$3" rows ledger
    rows="$WORK_DIR/$tag.tsv"; ledger="$WORK_DIR/$tag.ledger"
    python3 "$DATASET_DIR/fetch.py" "$1" "$2" "$3" "$4" "$rows" "$ledger" || return 1
    smard_insert "$1" "$rows" || return 1
    # Empty when the region has no series in this table - LU has no costs - and ClickHouse calls an
    # empty insert an error, which stopped the first full load at its first such unit.
    if [ -s "$ledger" ]; then
        ch --query "INSERT INTO \`$DB\`.smard_loaded (table, region, category, period_from, period_to, values)
                    FORMAT TSV" < "$ledger" || return 1
    fi
    log "$tag: $(wc -l < "$rows") values"
    rm -f "$rows" "$ledger"
}

# smard_run_units < "table region from to" lines. A unit that still fails after fetch.py's retries
# stops the run (status 255 makes xargs stop) rather than walking the queue into a refusing server.
smard_run_units() {
    DATASETS_NO_LOCK=1 xargs -r -P "$SMARD_JOBS" -L1 "$DATASET_DIR/populate/run.sh" --unit
}

smard_load_series() {
    awk -F'\t' -v OFS='\t' '{ gsub(/,/, "\x27,\x27", $9); $9 = "[\x27" $9 "\x27]"; print }' "$DATASET_DIR/series.tsv" \
    | ch --query "
        INSERT INTO \`$DB\`.smard_series (module_id, table, category, series, partner, unit, category_title, series_title, regions)
        SELECT * FROM input('module_id UInt32, table String, category String, series String, partner String, unit String,
                             category_title String, series_title String, regions Array(String)')
        WHERE (module_id, cityHash64(table, category, series, partner, unit, category_title, series_title, regions)) NOT IN (
            SELECT module_id, cityHash64(table, category, series, partner, unit, category_title, series_title, regions)
            FROM \`$DB\`.smard_series FINAL)
        FORMAT TSV"
}
