# GeoNames: the global gazetteer.
# https://www.geonames.org/  -  dumps at https://download.geonames.org/export/dump/
#
# 13.5 million places and 19.2 million alternate names, CC BY 4.0, no credentials and no rate
# limit. Eight files, 600 MB compressed, 2.5 GB of tab-separated text.
#
# A FULL SNAPSHOT EVERY TIME. GeoNames rebuilds the dump daily and also publishes daily
# modification and deletion deltas. The deltas are not used here: applying a deletion needs a
# mutation, which a plain_rewritable disk does not support, and a gazetteer that accumulated
# every place ever registered without ever losing one would drift away from the source in a way
# nothing could detect. So every table is replaced whole, which takes a few minutes, and the
# update runs weekly rather than daily because a global gazetteer does not change fast enough to
# justify rewriting 33 million rows every morning.
#
# TAB SEPARATED WITH NO ESCAPING, SO READ IT RAW. The source documents these as plain
# tab-delimited UTF-8, and 25 rows of allCountries carry a literal backslash in a place name
# ('Oliphant \ Ont'). ClickHouse's TabSeparated treats backslash as an escape introducer, which
# is a silent corruption of exactly those rows; TabSeparatedRaw is what the files actually are.
#
# THE FILTERS GO INSIDE A SUBQUERY, BEFORE THE CAST. Written the obvious way -
#   SELECT toUInt32OrZero(geonameid) AS geonameid ... WHERE geonameid != ''
# - the alias shadows the source column and the WHERE compares a UInt32 to a string. That is not
# a no-op that quietly returns everything; it is "Cannot convert string '' to type UInt32" and
# no rows at all. Cheap to spot here, because the insert fails; the dangerous version of the
# same mistake is a filter that silently matches nothing and loads an empty table.
#
# NO HEADERS. None of these files has one - except timeZones.txt, which does - so every column
# is declared positionally here. That makes the declaration the only record of what each column
# is, which is why geonames_columns below is checked against the field count of the real file
# before anything is loaded: a column added upstream would otherwise shift every value one place
# to the left without failing.

GEONAMES_BASE="${GEONAMES_BASE:-https://download.geonames.org/export/dump}"

# file -> number of tab-separated fields it must have. Checked, not assumed.
geonames_fields() {
    case "$1" in
        allCountries)      echo 19 ;;
        alternateNamesV2)  echo 10 ;;
        hierarchy)         echo 3  ;;
        countryInfo)       echo 19 ;;
        admin1CodesASCII)  echo 4  ;;
        admin2Codes)       echo 4  ;;
        featureCodes_en)   echo 3  ;;
        *)                 echo 0  ;;
    esac
}

# geonames_check <dir> <name> - the file exists, is not empty, and has the expected field count.
#
# Checked on a line well past the start, because the first line of a GeoNames file is
# occasionally a degenerate one and the whole point is to notice a shifted column.
geonames_check() {
    local dir="$1" f="$2" want got
    want="$(geonames_fields "$f")"
    [ -s "$dir/$f.txt" ] || die "$f.txt is missing or empty"
    got="$(grep -v '^#' "$dir/$f.txt" | sed -n '5p' | awk -F'\t' '{print NF}')"
    [ "${got:-0}" = "$want" ] \
        || die "$f.txt has $got tab-separated fields, expected $want - the format has changed and every column after the new one would be shifted"
}

# geonames_fetch <dir> - download and unpack everything.
geonames_fetch() {
    local dir="$1" f
    mkdir -p "$dir"
    for f in allCountries.zip alternateNamesV2.zip hierarchy.zip \
             countryInfo.txt admin1CodesASCII.txt admin2Codes.txt featureCodes_en.txt; do
        fetch "$GEONAMES_BASE/$f" "$dir/$f"
    done
    for f in allCountries alternateNamesV2 hierarchy; do
        [ -f "$dir/$f.txt" ] || unzip -o -q "$dir/$f.zip" -d "$dir" || die "could not unpack $f.zip"
    done
    # countryInfo.txt needs two things done to it that none of the other files do. It opens with
    # a block of '#' comment lines, the last of which is the header, and nothing in ClickHouse's
    # TSV reader skips comments. And it is the one file in the dump with DOS line endings - all
    # 252 of its lines - which TabSeparated rejects outright ("You have carriage return at end
    # of first row"). Both come off here rather than being worked around in the SELECT.
    sed -e '/^#/d' -e 's/\r$//' "$dir/countryInfo.txt" > "$dir/countryInfo.clean.txt"
    mv "$dir/countryInfo.clean.txt" "$dir/countryInfo.txt"
}

# The gazetteer. Numbers are converted explicitly: population is '0' rather than empty where it
# is unknown (see the .sql), elevation is empty for 95% of rows and becomes NULL, and the
# modification date is a plain ISO date.
geonames_select_places() {
    cat <<SQL
SELECT
    toUInt32OrZero(geonameid) AS geonameid,
    name, ascii_name, alternate_names,
    toFloat64OrZero(latitude) AS latitude,
    toFloat64OrZero(longitude) AS longitude,
    feature_class, feature_code, country_code, cc2,
    admin1_code, admin2_code, admin3_code, admin4_code,
    toUInt64OrZero(population) AS population,
    if(trim(elevation) = '', NULL, toInt32OrNull(elevation)) AS elevation,
    toInt32OrZero(dem) AS dem,
    timezone,
    toDateOrZero(modification_date) AS modification_date
FROM (
    SELECT * FROM file('$1', TabSeparatedRaw,
        'geonameid String, name String, ascii_name String, alternate_names String,
         latitude String, longitude String, feature_class String, feature_code String,
         country_code String, cc2 String, admin1_code String, admin2_code String,
         admin3_code String, admin4_code String, population String, elevation String,
         dem String, timezone String, modification_date String')
    WHERE geonameid != ''
)
SQL
}

# The flags are '1' or empty in the source, never '0'.
geonames_select_alternate_names() {
    cat <<SQL
SELECT
    toUInt32OrZero(alternate_name_id) AS alternate_name_id,
    toUInt32OrZero(geonameid) AS geonameid,
    isolanguage, alternate_name,
    is_preferred = '1' AS is_preferred,
    is_short = '1' AS is_short,
    is_colloquial = '1' AS is_colloquial,
    is_historic = '1' AS is_historic,
    valid_from, valid_to
FROM (
    SELECT * FROM file('$1', TabSeparatedRaw,
        'alternate_name_id String, geonameid String, isolanguage String, alternate_name String,
         is_preferred String, is_short String, is_colloquial String, is_historic String,
         valid_from String, valid_to String')
    WHERE geonameid != '' AND alternate_name_id != ''
)
SQL
}

geonames_select_hierarchy() {
    cat <<SQL
SELECT toUInt32OrZero(parent_id) AS parent_id,
       toUInt32OrZero(child_id) AS child_id,
       relation_type
FROM (
    SELECT parent_id, child_id, relation_type
    FROM file('$1', TabSeparatedRaw, 'parent_id String, child_id String, relation_type String')
    WHERE parent_id != '' AND child_id != ''
)
SQL
}

geonames_select_countries() {
    cat <<SQL
SELECT iso, iso3, toUInt16OrZero(iso_numeric) AS iso_numeric, fips, country_name, capital,
       toFloat64OrZero(area_sqkm) AS area_sqkm,
       toUInt64OrZero(population) AS population,
       continent, tld, currency_code, currency_name, phone,
       postal_code_format, postal_code_regex, languages,
       toUInt32OrZero(geonameid) AS geonameid,
       neighbours, equivalent_fips_code
FROM file('$1', TabSeparatedRaw,
    'iso String, iso3 String, iso_numeric String, fips String, country_name String,
     capital String, area_sqkm String, population String, continent String, tld String,
     currency_code String, currency_name String, phone String, postal_code_format String,
     postal_code_regex String, languages String, geonameid String, neighbours String,
     equivalent_fips_code String')
WHERE iso != ''
SQL
}

# admin1 and admin2 in one table. The source key is the composite - 'AD.06', 'AE.01.101' - and
# it is kept whole as well as split, because a join from geonames has to rebuild the composite
# and a human reading the table wants the parts.
geonames_select_admin() {
    local a1="$1" a2="$2"
    cat <<SQL
SELECT toUInt8(1) AS level, code, splitByChar('.', code)[1] AS country_code,
       splitByChar('.', code)[2] AS admin1_code, '' AS admin2_code,
       name, ascii_name, toUInt32OrZero(geonameid) AS geonameid
FROM file('$a1', TabSeparatedRaw, 'code String, name String, ascii_name String, geonameid String')
WHERE code != '' AND length(splitByChar('.', code)) = 2
UNION ALL
SELECT toUInt8(2), code, splitByChar('.', code)[1],
       splitByChar('.', code)[2], splitByChar('.', code)[3],
       name, ascii_name, toUInt32OrZero(geonameid)
FROM file('$a2', TabSeparatedRaw, 'code String, name String, ascii_name String, geonameid String')
WHERE code != '' AND length(splitByChar('.', code)) = 3
SQL
}

# featureCodes_en.txt keys rows as 'CLASS.CODE' and ends with a row literally called 'null'.
# Splitting the key is what lets the class be grouped on; the 'null' row has no dot and is
# dropped rather than becoming a feature class of 'null'.
geonames_select_feature_codes() {
    cat <<SQL
SELECT splitByChar('.', code)[1] AS feature_class,
       splitByChar('.', code)[2] AS feature_code,
       name, description
FROM file('$1', TabSeparatedRaw, 'code String, name String, description String')
WHERE length(splitByChar('.', code)) = 2
SQL
}

# geonames_replace <table> <select> <minimum rows>
# Build in staging, refuse to swap if the result is short, then replace. The minimum is the
# point: a dump that downloads and unpacks but parses to nothing must not replace a good table
# with an empty one.
geonames_replace() {
    local t="$1" sel="$2" min="$3" s rows
    s="$(create_staging "$t")"
    ch_insert_local "$s" "$sel" --max_memory_usage 20000000000 \
        || { ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"; die "$t: the insert failed"; }
    rows="$(ch_query "SELECT count() FROM \`$DB\`.\`$s\`")"
    if [ "${rows:-0}" -lt "$min" ]; then
        ch_query "DROP TABLE IF EXISTS \`$DB\`.\`$s\`"
        die "$t: only $(printf "%'d" "${rows:-0}") rows, expected at least $(printf "%'d" "$min"); not replacing the table"
    fi
    replace_from_staging "$t" "$s"
    log "$t: $(printf "%'d" "$rows") rows"
}

# geonames_load <dir> - every table, from an unpacked dump.
geonames_load() {
    local dir="$1" f
    for f in allCountries alternateNamesV2 hierarchy countryInfo admin1CodesASCII admin2Codes featureCodes_en; do
        geonames_check "$dir" "$f"
    done
    # Small tables first, so that a failure on the 13-million-row one still leaves the lookups
    # describing what the gazetteer holds.
    geonames_replace geonames_feature_codes   "$(geonames_select_feature_codes "$dir/featureCodes_en.txt")" 500
    geonames_replace geonames_countries       "$(geonames_select_countries "$dir/countryInfo.txt")" 200
    geonames_replace geonames_admin_divisions "$(geonames_select_admin "$dir/admin1CodesASCII.txt" "$dir/admin2Codes.txt")" 20000
    geonames_replace geonames_hierarchy       "$(geonames_select_hierarchy "$dir/hierarchy.txt")" 100000
    geonames_replace geonames                 "$(geonames_select_places "$dir/allCountries.txt")" 10000000
    geonames_replace geonames_alternate_names "$(geonames_select_alternate_names "$dir/alternateNamesV2.txt")" 10000000
}
