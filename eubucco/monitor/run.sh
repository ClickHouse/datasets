#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 198.3 million across 27 countries, against the headline figure of "200 million" the authors
# quote - the remainder is rows the source drops for having no usable outline.
assert_min_rows eubucco 195000000

# TWENTY-SEVEN: 26 EU member states plus Switzerland. There is no Malta file in the source at
# all, so asserting the exact number means a release that adds it - or loses a country - is
# noticed rather than quietly changing what "Europe" means in this table.
assert_query "all 27 countries are loaded" "
    SELECT uniqExact(country) = 27 FROM \`$DB\`.eubucco"
assert_query "Malta is still absent from the source" "
    SELECT countIf(country = 'MLT') = 0 FROM \`$DB\`.eubucco"
# Italy is the country that forced the WKB decode: its file mixes Polygon and MultiPolygon and
# no single declared geometry type can read it. All 20,674,153 of its buildings are here, and
# 1,002 of them are the multipolygons that used to cost the other twenty million.
assert_query "Italy is complete" "
    SELECT countIf(country = 'ITA') = 20674153 FROM \`$DB\`.eubucco"
assert_query "Italy's multipolygons survived the decode" "
    SELECT countIf(length(footprint) > 1) BETWEEN 900 AND 1100
    FROM \`$DB\`.eubucco WHERE country = 'ITA'"
# FRANCE, NOT GERMANY. The obvious guess is wrong: France contributes 47.8 million building
# records to Germany's 43.6 million, because the French cadastre splits into more individual
# structures than the German one, not because France has more buildings.
assert_query "France and Germany are the two largest" "
    SELECT groupArray(country) = ['FRA', 'DEU'] FROM (
        SELECT country FROM \`$DB\`.eubucco GROUP BY country ORDER BY count() DESC LIMIT 2)"

# "EUROPE" HERE IS POLITICAL, AND THE BOUNDS HAVE TO REACH THE ATLANTIC. Spain brings 602,120
# buildings in the Canary Islands, at 28 N off the Moroccan coast, and Portugal brings 117,571
# in Madeira and the Azores, the furthest at 31 W - a thousand miles into the ocean. Both are
# EU outermost regions and both belong here; a mainland bounding box would reject them.
#
# What this is really guarding is the reprojection. EUBUCCO's own CRS is ETRS89-LAEA in metres
# and this mirror is reprojected to lon/lat, which is exactly the step that silently yields
# coordinates in the millions.
assert_query "every building is in Europe or its Atlantic regions" "
    SELECT countIf(lat < 27 OR lat > 72 OR lon < -32 OR lon > 35) / count() < 0.0001
    FROM \`$DB\`.eubucco"
assert_query "coordinates are degrees, not metres" "
    SELECT max(abs(lat)) < 90 AND max(abs(lon)) < 180 FROM \`$DB\`.eubucco"

# Footprints. A building is a closed ring of at least four points; areas run from a shed to an
# airport terminal.
# footprint[1][1], not footprint[1]. Since the column became a MultiPolygon, footprint[1] is
# the first POLYGON and its length is how many rings it has - one for most buildings - so
# asking for four or more there rejects nearly every row. The outer ring, which is the thing
# that needs at least four points to close, is one level further in.
assert_query "every building has an outline" "
    SELECT countIf(length(footprint) = 0 OR length(footprint[1]) = 0 OR length(footprint[1][1]) < 4) = 0
    FROM \`$DB\`.eubucco"
assert_query "courtyards survived the load" "
    SELECT countIf(length(footprint) > 1) > 0 FROM \`$DB\`.eubucco"
assert_query "footprint areas are plausible" "
    SELECT countIf(area_m2 <= 0 OR area_m2 > 1000000) / count() < 0.001 FROM \`$DB\`.eubucco"
assert_query "the median building is house-sized" "
    SELECT median(area_m2) BETWEEN 50 AND 300 FROM \`$DB\`.eubucco"

# THE ATTRIBUTES ARE PATCHY AND THAT IS THE POINT. The authors report 73% with height, 24%
# with age and 46% with type; these are loose bands around those, so that a load which lost a
# column entirely - as inference does to `type` in the countries where it is all NULL - fails
# here instead of looking like a country that simply does not record it.
assert_query "most buildings have a height" "
    SELECT countIf(height IS NOT NULL) / count() > 0.5 FROM \`$DB\`.eubucco"
assert_query "a quarter have a construction year" "
    SELECT countIf(construction_year IS NOT NULL) / count() BETWEEN 0.1 AND 0.6 FROM \`$DB\`.eubucco"
assert_query "the type column survived inference" "
    SELECT countIf(type != '' AND type != 'unknown') / count() BETWEEN 0.2 AND 0.8 FROM \`$DB\`.eubucco"
assert_query "type is the harmonised vocabulary" "
    SELECT countIf(type NOT IN ('', 'residential', 'non-residential', 'unknown')) = 0 FROM \`$DB\`.eubucco"

# Heights are of the structure. Europe's tallest building is the Lakhta Center at 462 m, which
# is outside this coverage; the tallest inside it is around 300 m.
assert_query "heights are plausible" "
    SELECT countIf(height < 0 OR height > 400) / count() < 0.0001
    FROM \`$DB\`.eubucco WHERE height IS NOT NULL"

monitor_finish
