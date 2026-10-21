#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# 177.6 million across 26 countries. The headline figure for EUBUCCO is "200 million", which
# includes Italy's 20.7 million that cannot be read - see the README.
assert_min_rows eubucco 170000000

# TWENTY-SIX, AND BOTH ABSENCES ARE KNOWN. The source ships 26 EU member states plus
# Switzerland - there is no Malta file at all - and Italy's file cannot be read by ClickHouse
# (see the README). Asserting the exact number means a release that adds Malta, or a ClickHouse
# that learns to read Italy, is noticed rather than quietly changing what "Europe" means here.
assert_query "the 26 readable countries are loaded" "
    SELECT uniqExact(country) = 26 FROM \`$DB\`.eubucco"
assert_query "Malta is still absent from the source" "
    SELECT countIf(country = 'MLT') = 0 FROM \`$DB\`.eubucco"
assert_query "Italy is still unreadable" "
    SELECT countIf(country = 'ITA') = 0 FROM \`$DB\`.eubucco"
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
assert_query "every building has an outline" "
    SELECT countIf(length(footprint) = 0 OR length(footprint[1]) < 4) = 0 FROM \`$DB\`.eubucco"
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
