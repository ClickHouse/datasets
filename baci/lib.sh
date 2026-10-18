# BACI: CEPII's reconciled bilateral trade database, product level.
# https://www.cepii.fr/CEPII/en/bdd_modele/bdd_modele_item.asp?id=37
#
# One zip per Harmonized System revision, each holding one CSV per year plus the country and
# product code tables. No credentials, no registration, no rate limit; licence Etalab 2.0, which
# permits redistribution with attribution. 2.3 GB compressed for HS92, 8.4 GB unpacked, 258.6
# million rows.
#
# WHY NOT ALL SEVEN REVISIONS. CEPII publishes the same trade in HS92, HS96, HS02, HS07, HS12,
# HS17 and HS22. These are not seven datasets, they are one dataset in seven classifications -
# the Harmonized System is renumbered every few years and CEPII reclassifies the whole history
# into each - so loading all of them would be 1.5 billion rows of which six sevenths are
# restatements, and any query that forgot to filter would count world trade seven times. HS92 is
# the one that covers the entire 1995-2023 period in a single consistent nomenclature, which is
# what a long panel needs. BACI_HS is settable if another is ever wanted; the tables are keyed by
# it so a second revision can be appended without recreating anything.
#
# A YEAR IS THE UNIT OF WORK. Nine million rows and 300 MB of CSV each, recorded in baci_years.
# The load appends and a failed year undoes its own parts by name - no table in this collection is
# partitioned - so the ledger is what says whether a year is in.
#
# A NEW RELEASE RESTATES EVERYTHING. CEPII re-estimates the reconciliation from scratch each
# January, so V202501 and V202401 disagree about 2010. Mixing them in one table would be
# indefensible, and appending the new one would double every year. baci_load therefore refuses to
# add a year from a version different from the one already loaded, and the update script's answer
# to a new release is to reload the whole table from empty.

BACI_BASE="${BACI_BASE:-https://www.cepii.fr/DATA_DOWNLOAD/baci/data}"
BACI_HS="${BACI_HS:-HS92}"
BACI_VERSION="${BACI_VERSION:-V202501}"
# CEPII serves these from a university host and a release is 2.3 GB. One download, then every year
# is read from the unpacked directory - there is nothing to parallelise over the network here.
BACI_JOBS="${BACI_JOBS:-3}"

baci_zip_url() { printf '%s/BACI_%s_%s.zip' "$BACI_BASE" "$BACI_HS" "$BACI_VERSION"; }
baci_version_tag() { printf '%s' "${BACI_VERSION#V}"; }

# baci_loaded_version - the release already in the tables, or empty.
baci_loaded_version() {
    ch_query "SELECT any(version) FROM \`$DB\`.baci_years FINAL WHERE hs = '$BACI_HS'" 2>/dev/null
}

# baci_years_present - years already recorded for this nomenclature and version.
baci_years_present() {
    ch_query "SELECT year FROM \`$DB\`.baci_years FINAL
              WHERE hs = '$BACI_HS' AND version = '$(baci_version_tag)' ORDER BY year" 2>/dev/null
}

# baci_check_header <csv> - the data files are t,i,j,k,v,q and nothing else.
#
# Checked rather than assumed because the column order is the whole meaning of the file: if CEPII
# ever swaps i and j, every flow in the table reverses direction and nothing about the load fails.
baci_check_header() {
    local f="$1" got
    got="$(head -1 "$f" | tr -d '\r" ')"
    [ "$got" = "t,i,j,k,v,q" ] || die "$(basename "$f"): expected header t,i,j,k,v,q but found '$got'"
}

# baci_select_year <csv>
#
# Read as strings and converted explicitly. Inference would see a column of digits for `k` and
# make it a number, which drops the leading zero from the 347 HS6 codes that have one - 010111
# becomes 10111, joins to nothing in baci_products, and takes every live horse with it. The same
# applies to `q`: inference on a sample that happens to miss the empty ones would make it
# non-nullable and then fail, or worse, read a blank as 0 and assert that 275,073 flows weighed
# nothing.
baci_select_year() {
    local csv="$1"
    cat <<SQL
SELECT
    '$BACI_HS' AS hs,
    toUInt16(t) AS year,
    toUInt16(i) AS exporter,
    toUInt16(j) AS importer,
    k AS product,
    toFloat64(v) AS value,
    if(trim(q) = '', NULL, toFloat64OrNull(trim(q))) AS quantity
FROM file('$csv', CSVWithNames, 't String, i String, j String, k String, v String, q String')
WHERE t != '' AND k != ''
SQL
}

# baci_load_year <dir> <year>
baci_load_year() {
    local dir="$1" y="$2" csv qid rows source_rows bytes
    csv="$dir/BACI_${BACI_HS}_Y${y}_${BACI_VERSION}.csv"
    [ -f "$csv" ] || { warn "$y: $(basename "$csv") is not in the release"; return 0; }
    baci_check_header "$csv"

    source_rows=$(( $(wc -l < "$csv") - 1 ))
    bytes="$(stat -c%s "$csv")"
    [ "$source_rows" -gt 0 ] || { warn "$y: the file is empty"; return 1; }

    qid="baci-$BACI_HS-$y-$(date -u +%s)"
    log "$y: $(printf "%'d" "$source_rows") rows, $(numfmt --to=iec "$bytes")"
    if ! INSERT_QUERY_ID="$qid" ch_insert_local baci "$(baci_select_year "$csv")" \
            --max_memory_usage 20000000000; then
        warn "$y: the insert failed"
        drop_parts_of baci "$qid"
        return 1
    fi
    rows="$(inserted_rows "$qid")"

    # The source states how many rows it holds and query_log states how many arrived. Equal is
    # the only acceptable answer: a short insert here would be a year of world trade quietly
    # missing a few million flows, which no later query would notice.
    if [ "${rows:-0}" != "$source_rows" ]; then
        warn "$y: the file holds $(printf "%'d" "$source_rows") rows but $(printf "%'d" "${rows:-0}") were inserted; undoing"
        drop_parts_of baci "$qid"
        return 1
    fi

    ch_query "INSERT INTO \`$DB\`.baci_years
              (hs, year, version, source_rows, rows_loaded, bytes, loaded_at)
              VALUES ('$BACI_HS', $y, '$(baci_version_tag)', $source_rows, $rows, $bytes, now())" >/dev/null
    log "$y: $(printf "%'d" "$rows") rows loaded"
}

# baci_load_codes <dir> - the country and product tables, replaced whole.
baci_load_codes() {
    local dir="$1" cc pc s
    cc="$dir/country_codes_${BACI_VERSION}.csv"
    pc="$dir/product_codes_${BACI_HS}_${BACI_VERSION}.csv"
    [ -f "$cc" ] || die "country codes missing: $(basename "$cc")"
    [ -f "$pc" ] || die "product codes missing: $(basename "$pc")"

    # The filter is inside, before the cast. Written as
    #   SELECT toUInt16(country_code) AS country_code ... WHERE country_code != ''
    # the alias shadows the source column and the WHERE compares a UInt16 to a string, which is
    # not a no-op - it is "Cannot convert string '' to type UInt16" and no rows at all.
    s="$(create_staging baci_countries)"
    ch_insert_local "$s" "
        SELECT toUInt16(country_code) AS country_code, country_name, country_iso2, country_iso3
        FROM (
            SELECT country_code, country_name, country_iso2, country_iso3
            FROM file('$cc', CSVWithNames,
                      'country_code String, country_name String, country_iso2 String, country_iso3 String')
            WHERE country_code != ''
        )" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "country codes failed to load"; }
    replace_from_staging baci_countries "$s"

    # Only this nomenclature's products are replaced; another revision's rows, if one is ever
    # added, are a different (hs, product) space and must survive.
    s="$(create_staging baci_products)"
    ch_insert_local "$s" "
        SELECT '$BACI_HS' AS hs, code AS product, description
        FROM file('$pc', CSVWithNames, 'code String, description String')
        WHERE code != ''" \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "product codes failed to load"; }
    ch_query "INSERT INTO \`$DB\`.\`$s\` SELECT * FROM \`$DB\`.baci_products WHERE hs != '$BACI_HS'" >/dev/null
    replace_from_staging baci_products "$s"

    log "codes: $(table_rows baci_countries) countries, $(table_rows baci_products) products"
}

# baci_guard_version - refuse to mix releases.
#
# CEPII re-estimates the whole reconciliation each January, so 2010 in V202501 is not 2010 in
# V202401. A table holding some years from each would be wrong in a way no assertion about row
# counts could see, and appending a new release over an old one would double every year.
baci_guard_version() {
    local have want
    have="$(baci_loaded_version)"
    want="$(baci_version_tag)"
    [ -n "$have" ] && [ "$have" != "$want" ] || return 0
    die "the tables hold release $have and this is $want. A release restates the whole history, so
  these cannot be mixed. To move to $want, drop the data and reload:
      clickhouse-client -q \"TRUNCATE TABLE \\\`$DB\\\`.baci\"
      clickhouse-client -q \"TRUNCATE TABLE \\\`$DB\\\`.baci_years\"
  then run populate again."
}
