#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows zcta 300000
assert_min_rows zcta_files 10

assert_query "the table holds what the ledger counted" "
    SELECT (SELECT count() FROM \`$DB\`.zcta)
         = (SELECT sum(areas) FROM \`$DB\`.zcta_files FINAL)"
assert_query "every vintage from 2012 is loaded" "
    SELECT min(vintage) = 2012 AND count() >= 14 FROM \`$DB\`.zcta_files FINAL"
assert_query "a code appears once in a vintage" "
    SELECT count() = uniqExact((vintage, zcta)) FROM \`$DB\`.zcta"

# Thirty-three thousand-odd areas in every vintage. A vintage far off that is a truncated
# download that still parsed.
assert_query "every vintage has about the same number of areas" "
    SELECT countIf(n < 25000 OR n > 45000) = 0 FROM (
        SELECT vintage, count() AS n FROM \`$DB\`.zcta GROUP BY vintage)"
assert_query "codes are five characters" "
    SELECT countIf(length(zcta) != 5) = 0 FROM \`$DB\`.zcta"

# The internal point is guaranteed to be inside the area - that is what distinguishes it from
# a centroid - so this is the end-to-end check that the rings were assembled the right way
# round. A sample, because it is a point-in-polygon test per row.
assert_query "the internal point falls inside the boundary" "
    SELECT countIf(NOT pointInPolygon((lon, lat), geom)) / count() < 0.02 FROM (
        SELECT lat, lon, geom FROM \`$DB\`.zcta WHERE vintage = (
            SELECT max(vintage) FROM \`$DB\`.zcta) LIMIT 2000)"
# The fifty states and the territories, which is wider than the lower 48 in both directions:
# American Samoa is at -14.3 degrees latitude and Guam at +144.7 longitude, so this is not
# the -180..-64 box the continental United States would suggest.
assert_query "the areas are in the United States and its territories" "
    SELECT min(lat) > -15 AND max(lat) < 72 AND min(lon) > -180 AND max(lon) < 146
    FROM \`$DB\`.zcta"
assert_query "every area has geometry" "
    SELECT countIf(length(geom) = 0) = 0 FROM \`$DB\`.zcta"
# New York 10001 is Midtown Manhattan and is about 1.6 km2 of land in every vintage; if this
# moves, the shapefile columns have been read in the wrong order.
assert_query "10001 is still Midtown Manhattan" "
    SELECT countIf(land_m2 BETWEEN 1000000 AND 2500000) = count()
    FROM \`$DB\`.zcta WHERE zcta = '10001'"

monitor_finish
