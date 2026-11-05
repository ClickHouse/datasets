#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows geonames 12000000
assert_min_rows geonames_alternate_names 15000000
assert_min_rows geonames_hierarchy 400000
assert_min_rows geonames_admin_divisions 40000
assert_min_rows geonames_countries 240
assert_min_rows geonames_feature_codes 600

# Identity. geonameid is the key everything else joins on, so a duplicate would silently double
# every join through it.
assert_query "a geonameid appears once" "
    SELECT count() = uniqExact(geonameid) FROM \`$DB\`.geonames"
assert_query "an alternate name id appears once" "
    SELECT count() = uniqExact(alternate_name_id) FROM \`$DB\`.geonames_alternate_names"
assert_query "no geonameid is zero" "
    SELECT countIf(geonameid = 0) = 0 FROM \`$DB\`.geonames"

# Referential integrity, in the direction that matters. An alternate name for a place that is
# not in the gazetteer is unusable; the reverse - a place with no alternate names - is normal.
assert_query "almost every alternate name belongs to a known place" "
    SELECT count() / (SELECT count() FROM \`$DB\`.geonames_alternate_names) < 0.001
    FROM \`$DB\`.geonames_alternate_names
    WHERE geonameid NOT IN (SELECT geonameid FROM \`$DB\`.geonames)"
assert_query "every feature class and code in use is described" "
    SELECT count() = 0 FROM
    (SELECT DISTINCT feature_class, feature_code FROM \`$DB\`.geonames
     WHERE feature_code != '' AND feature_class != '')
    WHERE (feature_class, feature_code) NOT IN
        (SELECT (feature_class, feature_code) FROM \`$DB\`.geonames_feature_codes)"
# All but a handful. GeoNames keeps a few places under country codes that countryInfo.txt no
# longer lists - today exactly one, a populated place still filed under 'YU' for Yugoslavia.
# The tolerance is on places rather than codes, so a countries table that failed to load (which
# would orphan all thirteen million) still fails this.
assert_query "all but a handful of places have a known country code" "
    SELECT count() < 1000 FROM \`$DB\`.geonames
    WHERE country_code != '' AND country_code NOT IN (SELECT iso FROM \`$DB\`.geonames_countries)"

# COORDINATES, which is what a gazetteer is for. Out of range means a column shifted; exactly
# (0,0) in quantity means a parse failure filling in zeroes, since Null Island is in the ocean
# and GeoNames has only a handful of legitimate rows near it.
assert_query "every coordinate is on Earth" "
    SELECT countIf(latitude < -90 OR latitude > 90 OR longitude < -180 OR longitude > 180) = 0
    FROM \`$DB\`.geonames"
assert_query "almost nothing sits at exactly (0, 0)" "
    SELECT countIf(latitude = 0 AND longitude = 0) < 1000 FROM \`$DB\`.geonames"

# The population trap, asserted so it cannot quietly change shape. 96% of places carry 0, which
# means "not recorded" - if that ever became 5% or 100% the meaning of every population query
# written against this table would have changed.
assert_query "population is recorded for a small minority of places" "
    SELECT countIf(population > 0) / count() BETWEEN 0.001 AND 0.2 FROM \`$DB\`.geonames"
assert_query "the largest populations are plausible city sizes" "
    SELECT max(population) BETWEEN 1e7 AND 1e9 FROM \`$DB\`.geonames WHERE feature_class = 'P'"

# The other trap: isolanguage is not always a language. wkdt and link carry Wikidata ids and
# URLs, and a search index built without excluding them offers 'Q649' as a name for Moscow.
# Both kinds must be present; if the pseudo-languages vanished, queries written to exclude them
# would start silently returning different results.
assert_query "the alternate names table carries both names and identifiers" "
    SELECT countIf(isolanguage = 'wkdt') > 0 AND countIf(isolanguage = 'link') > 0
       AND countIf(isolanguage = '') > 0
    FROM \`$DB\`.geonames_alternate_names"
assert_query "identifiers are a minority of the alternate names" "
    SELECT countIf(isolanguage IN ('wkdt', 'link', 'post')) / count() < 0.3
    FROM \`$DB\`.geonames_alternate_names"

# The admin tables are keyed by the composite code, which is the thing people get wrong. These
# check the composite is well formed, since a join from geonames rebuilds it by hand.
assert_query "level 1 codes are COUNTRY.ADMIN1 and level 2 are COUNTRY.ADMIN1.ADMIN2" "
    SELECT countIf(level = 1 AND length(splitByChar('.', code)) != 2) = 0
       AND countIf(level = 2 AND length(splitByChar('.', code)) != 3) = 0
    FROM \`$DB\`.geonames_admin_divisions"
assert_query "an admin code appears once per level" "
    SELECT count() = uniqExact((level, code)) FROM \`$DB\`.geonames_admin_divisions"
assert_query "most places with an admin1 code can be joined to its name" "
    WITH (SELECT count() FROM \`$DB\`.geonames WHERE admin1_code != '') AS n
    SELECT count() / n > 0.95 FROM \`$DB\`.geonames AS g
    INNER JOIN \`$DB\`.geonames_admin_divisions AS a
      ON a.level = 1 AND a.code = concat(g.country_code, '.', g.admin1_code)
    WHERE g.admin1_code != ''"

# Anchors on places that are not going to move. These catch a shifted column or a coordinate
# swap in a way no structural check can.
assert_query "Tokyo is where Tokyo is" "
    SELECT abs(latitude - 35.69) < 0.5 AND abs(longitude - 139.69) < 0.5
    FROM \`$DB\`.geonames WHERE geonameid = 1850147"
assert_query "Mount Everest is a mountain in the right place" "
    SELECT feature_class = 'T' AND abs(latitude - 27.99) < 0.5 AND abs(longitude - 86.93) < 0.5
    FROM \`$DB\`.geonames WHERE geonameid = 1283416"
assert_query "the feature classes are the nine GeoNames publishes" "
    SELECT length(arrayFilter(c -> NOT has(['A','H','L','P','R','S','T','U','V'], c),
        (SELECT groupUniqArray(feature_class) FROM \`$DB\`.geonames WHERE feature_class != ''))) = 0"
assert_query "populated places are the bulk of the gazetteer's named settlements" "
    SELECT countIf(feature_class = 'P') > 3000000 FROM \`$DB\`.geonames"

# The countries table is the join to the rest of the collection, so its codes must be usable.
assert_query "country ISO codes are two and three letters" "
    SELECT countIf(length(iso) != 2) = 0 AND countIf(iso3 != '' AND length(iso3) != 3) = 0
    FROM \`$DB\`.geonames_countries"
assert_query "the countries table joins to world_bank_wdi on iso3" "
    SELECT count() > 180 FROM \`$DB\`.geonames_countries
    WHERE iso3 IN (SELECT country_code FROM \`$DB\`.world_bank_wdi_countries)"

monitor_finish
