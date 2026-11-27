# French fuel prices: every price report from every filling station since 2007.
#
# https://donnees.roulez-eco.fr/opendata/annee/<YYYY>  -  Licence Ouverte / Open Licence 2.0
#
# One zip per year, each holding one XML file of every station that reported that year with all
# of its price reports nested inside it. 2007 is 9 MB zipped and 68 MB of XML; recent years are
# ~33 MB and ~385 MB. 460 MB zipped and 4.6 GB of XML for all twenty years.
#
# The CURRENT year's file is regenerated every night around 23:40 Paris time with everything
# reported so far, so the nightly update is a full rebuild: re-download the files whose size or
# Last-Modified changed (the current year, and in early January the year that just closed), parse
# all twenty, and swap every table in from staging. The closed years never change - their
# Last-Modified dates go back to 2015 - so they are cached in $STATE_DIR/files and re-parsed,
# not re-fetched. Parsing all of them takes about a minute with eight workers; the swap of ~70 M
# narrow rows takes a few more. Rebuilding beats appending here for three reasons: the shortages
# and closures are re-listed in every file they overlap, so a year's rows cannot be appended
# twice without duplicating them; a station's description changes in place; and a full replace
# from staging has no ledger-after-insert window to get wrong - an interrupted run leaves only a
# staging table, which the next run drops.
#
# The /opendata/jour (yesterday) and /opendata/instantane (last ten minutes) feeds on the same
# host are not loaded: the yearly file already contains yesterday by the time this runs.
#
# Parsing is fr_fuel_prices/parse.py (stdlib only); it writes the attributes verbatim and every
# conversion happens in the SELECTs below, where the unit change of 2022 is handled.

FFP_BASE="${FFP_BASE:-https://donnees.roulez-eco.fr/opendata/annee}"
FFP_FIRST_YEAR="${FFP_FIRST_YEAR:-2007}"
FFP_JOBS="${FFP_JOBS:-8}"

# The year the yearly files switched from thousandths of a euro to euros. Measured: no value in
# 2007-2021 has a decimal point and none is below 1 except as junk; 99.9% of 2022's do.
FFP_EURO_FROM=2022

ffp_years() { seq "${FFP_FROM:-$FFP_FIRST_YEAR}" "$(date -u +%Y)"; }

# ffp_fetch_year <year> -> prints "<bytes>\t<last modified>" of the cached zip, or fails
ffp_fetch_year() {
    local y="$1" url="$FFP_BASE/$1" dest="$STATE_DIR/files/$1.zip" head lm
    head="$(curl -fsSIL --max-time 120 "$url" 2>/dev/null)" || return 1
    lm="$(sed -n -E 's/^[Ll]ast-[Mm]odified: *(.*)/\1/p' <<<"$head" | tr -d '\r' | tail -n1)"
    fetch "$url" "$dest" || return 1
    [ -s "$dest" ] || return 1
    unzip -tq "$dest" >/dev/null 2>&1 || { warn "$y: $dest is not a valid zip"; rm -f "$dest"; return 1; }
    printf '%s\t%s\n' "$(stat -c %s "$dest")" "$lm"
}

# ffp_unpack_year <year> <out dir> -> unzips the year's XML to <out dir>/<year>.xml
ffp_unpack_year() {
    local y="$1" out="$2" xml
    rm -rf "$out/$y.x"; mkdir -p "$out/$y.x"
    unzip -oq "$STATE_DIR/files/$y.zip" -d "$out/$y.x" || return 1
    xml="$(find "$out/$y.x" -name '*.xml' | head -1)"
    [ -n "$xml" ] || { warn "$y: no XML in the zip"; return 1; }
    mv "$xml" "$out/$y.xml"
    rm -rf "$out/$y.x"
}

# The year is taken from the FILE NAME, not from a column, so that a file that parsed to the
# wrong shape cannot silently land under year 0.
FFP_YEAR="toUInt16(extract(_file, '^(\\\\d{4})\\\\.'))"

ffp_prices_select() {
    cat <<SQL
SELECT
    fuel_name AS fuel,
    toUInt32(sid) AS station_id,
    parseDateTimeBestEffort(maj, 'Europe/Paris') AS time,
    if($FFP_YEAR < $FFP_EURO_FROM, toDecimal32(v, 3) / 1000, toDecimal32(v, 3)) AS price,
    toUInt8(fid) AS fuel_id,
    $FFP_YEAR AS year
FROM file('$1/*.prices.tsv', TSV, 'sid String, fid String, fuel_name String, maj String, v String')
SQL
}

ffp_stations_select() {
    cat <<SQL
SELECT
    toUInt32(sid) AS station_id,
    $FFP_YEAR AS year,
    toFloat64OrNull(lat) / 100000 AS latitude,
    toFloat64OrNull(lon) / 100000 AS longitude,
    cp AS postcode,
    ville AS city,
    adresse AS address,
    if(trimBoth(pop) = '', 'N', trimBoth(pop)) AS road_type,
    services,
    replace(od, '.', ':') AS open_from,
    replace(of, '.', ':') AS open_to,
    arrayFilter(x -> x != '', splitByChar(';', sj)) AS closed_days,
    toUInt8(auto = '1') AS automat_24_24,
    CAST(arrayMap(t -> (toUInt8OrZero(t.1), toUInt8(t.2 = '1'), replace(t.3, '.', ':'), replace(t.4, '.', ':')), h),
         'Array(Tuple(day UInt8, closed UInt8, opens String, closes String))') AS hours
FROM file('$1/*.stations.tsv', TSV,
    'sid String, lat String, lon String, cp String, pop String, adresse String, ville String,
     services Array(String), od String, of String, sj String, auto String,
     h Array(Tuple(String, String, String, String))')
SQL
}

ffp_outages_select() {
    cat <<SQL
SELECT
    toUInt32(sid) AS station_id,
    fuel_name AS fuel,
    parseDateTime64BestEffort(d, 0, 'Europe/Paris') AS start,
    parseDateTime64BestEffortOrNull(f, 0, 'Europe/Paris') AS \`end\`,
    t AS kind,
    toUInt8OrZero(fid) AS fuel_id,
    $FFP_YEAR AS year
FROM file('$1/*.outages.tsv', TSV, 'sid String, fid String, fuel_name String, d String, f String, t String')
SQL
}

ffp_closures_select() {
    cat <<SQL
SELECT
    toUInt32(sid) AS station_id,
    t AS kind,
    parseDateTime64BestEffort(d, 0, 'Europe/Paris') AS start,
    parseDateTime64BestEffortOrNull(f, 0, 'Europe/Paris') AS \`end\`,
    $FFP_YEAR AS year
FROM file('$1/*.closures.tsv', TSV, 'sid String, t String, d String, f String')
SQL
}

# ffp_build - the whole dataset, from the yearly files to swapped tables.
ffp_build() {
    local out="$WORK_DIR/parsed" ledger="$WORK_DIR/files.tsv" y meta bytes lm now cur
    cur="$(date -u +%Y)"
    now="$(date -u '+%F %T')"
    rm -rf "$out"; mkdir -p "$out" "$STATE_DIR/files"
    : > "$ledger"
    rm -f "$WORK_DIR/meta.tsv.new"

    local years=()
    for y in $(ffp_years); do
        if ! meta="$(ffp_fetch_year "$y")"; then
            # The current year's file does not exist for the first hours of January. Any other
            # missing year is the source refusing or gone, and a dataset missing a year is wrong
            # in a way no count announces - stop rather than publish it.
            if [ "$y" = "$cur" ] && [ "$(date -u +%j)" -le 7 ]; then
                warn "$y: no file yet this early in January; building without it"
                continue
            fi
            die "$y: could not fetch $FFP_BASE/$y"
        fi
        years+=("$y")
        bytes="${meta%%$'\t'*}"; lm="${meta#*$'\t'}"
        printf '%s\t%s\t%s\t%s\n' "$y" "$FFP_BASE/$y" "$bytes" "$lm" >> "$WORK_DIR/meta.tsv.new"
        r2_upload "$STATE_DIR/files/$y.zip" "$(r2_raw_prefix "annee/$y.zip")" || warn "$y: raw mirror failed"
    done
    mv "$WORK_DIR/meta.tsv.new" "$WORK_DIR/meta.tsv"
    log "parsing ${#years[@]} yearly files with $FFP_JOBS workers"

    for y in "${years[@]}"; do ffp_unpack_year "$y" "$out" || die "$y: could not unpack"; done
    # One line per year: "<year> prices=N stations=N outages=N closures=N". The year is put in
    # front of parse.py's line from the file name, so a worker cannot mislabel it.
    printf '%s\n' "${years[@]}" \
        | xargs -P "$FFP_JOBS" -I{} sh -c \
            'c="$(python3 -I "$1" "$2/$3.xml" "$2/$3")" && echo "$3 $c"' _ "$DATASET_DIR/parse.py" "$out" {} \
        > "$WORK_DIR/counts.txt" || die "parsing failed"
    [ "$(wc -l < "$WORK_DIR/counts.txt")" = "${#years[@]}" ] \
        || die "parsed $(wc -l < "$WORK_DIR/counts.txt") of ${#years[@]} files"
    rm -f "$out"/*.xml

    # The ledger: the server's facts about each file joined to the parser's counts of it.
    while read -r y c; do
        local p s o cl
        p="$(sed -n -E 's/^.*\bprices=([0-9]+).*$/\1/p' <<<"$c")"
        s="$(sed -n -E 's/^.*\bstations=([0-9]+).*$/\1/p' <<<"$c")"
        o="$(sed -n -E 's/^.*\boutages=([0-9]+).*$/\1/p' <<<"$c")"
        cl="$(sed -n -E 's/^.*\bclosures=([0-9]+).*$/\1/p' <<<"$c")"
        [ -n "$p" ] && [ -n "$s" ] && [ -n "$o" ] && [ -n "$cl" ] || die "$y: unreadable counts: $c"
        [ "$p" -gt 0 ] && [ "$s" -gt 0 ] || die "$y: parsed to $p prices at $s stations"
        meta="$(awk -F'\t' -v y="$y" '$1 == y' "$WORK_DIR/meta.tsv")"
        printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$y" "$(cut -f2 <<<"$meta")" "$(cut -f3 <<<"$meta")" \
            "$(cut -f4 <<<"$meta")" "$p" "$s" "$o" "$cl" "$now" >> "$ledger"
    done < "$WORK_DIR/counts.txt"

    local t s
    for t in fr_fuel_prices fr_fuel_prices_stations fr_fuel_prices_outages fr_fuel_prices_closures fr_fuel_prices_files; do
        s="$(create_staging "$t")"
        case "$t" in
            fr_fuel_prices)          ch_insert_local "$s" "$(ffp_prices_select "$out")" ;;
            fr_fuel_prices_stations) ch_insert_local "$s" "$(ffp_stations_select "$out")" ;;
            fr_fuel_prices_outages)  ch_insert_local "$s" "$(ffp_outages_select "$out")" ;;
            fr_fuel_prices_closures) ch_insert_local "$s" "$(ffp_closures_select "$out")" ;;
            fr_fuel_prices_files)    ch_insert_local "$s" "
                SELECT toUInt16(y) AS year, url, toUInt64(b) AS bytes,
                       parseDateTimeBestEffortOrNull(lm) AS last_modified,
                       toUInt64(p) AS prices, toUInt64(st) AS stations, toUInt64(o) AS outages,
                       toUInt64(c) AS closures, toDateTime(at) AS loaded_at
                FROM file('$ledger', TSV, 'y String, url String, b String, lm String, p String, st String, o String, c String, at String')" ;;
        esac || die "$t: the insert into $s failed"
    done

    # Every table must hold, per year, exactly what the parser counted - checked on the staging
    # tables, before anything readers see is touched. This is the check that catches a TSV read
    # in the wrong shape, which would otherwise load as plausible numbers of empty rows.
    local bad
    bad="$(ch_query "
        SELECT groupArray(toString(year)) FROM \`$DB\`.fr_fuel_prices_files_staging AS f
        LEFT JOIN (SELECT year, count() AS n FROM \`$DB\`.fr_fuel_prices_staging GROUP BY year) AS p USING year
        LEFT JOIN (SELECT year, count() AS n FROM \`$DB\`.fr_fuel_prices_stations_staging GROUP BY year) AS s USING year
        LEFT JOIN (SELECT year, count() AS n FROM \`$DB\`.fr_fuel_prices_outages_staging GROUP BY year) AS o USING year
        LEFT JOIN (SELECT year, count() AS n FROM \`$DB\`.fr_fuel_prices_closures_staging GROUP BY year) AS c USING year
        WHERE f.prices != p.n OR f.stations != s.n OR f.outages != o.n OR f.closures != c.n")" \
        || die "could not reconcile the staging tables with the parser's counts"
    [ "$bad" = "[]" ] || die "staged rows disagree with the parser for year(s) $bad; not swapping"

    for t in fr_fuel_prices fr_fuel_prices_stations fr_fuel_prices_outages fr_fuel_prices_closures fr_fuel_prices_files; do
        replace_from_staging "$t" "${t}_staging"
    done
    rm -rf "$out"
}
