#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

# The counts each DOI states. These are fixed releases, so anything else is a short read.
assert_query "maus_v1 has the 21,060 polygons PANGAEA.910894 states" "
    SELECT countIf(source = 'maus_v1') = 21060 FROM \`$DB\`.mining_polygons"
assert_query "maus_v2 has the 44,929 polygons PANGAEA.942325 states" "
    SELECT countIf(source = 'maus_v2') = 44929 FROM \`$DB\`.mining_polygons"
assert_query "tang_werner has the 74,548 polygons the Zenodo record states" "
    SELECT countIf(source = 'tang_werner') = 74548 FROM \`$DB\`.mining_polygons"
assert_unique mining_polygons "source, feature_id" "a feature id appears once per source"

# Country by country against the CSV Maus ship beside each GeoPackage: the same polygons, counted
# by the source. A country missing on either side shows up as a mismatch.
assert_query "every Maus country has the polygon count the source's summary gives" "
    SELECT count() = 0 FROM (
        SELECT source, iso3, count() AS n, sum(area_km2) AS a FROM \`$DB\`.mining_polygons
        WHERE source LIKE 'maus%' GROUP BY source, iso3) AS p
    FULL OUTER JOIN \`$DB\`.mining_area_per_country AS c USING (source, iso3)
    WHERE p.n != c.n_features OR abs(p.a - c.area_km2) > 0.001 * c.area_km2 + 0.001"
assert_query "maus_v2 covers the 101,583 km2 its abstract states" "
    SELECT round(sum(area_km2)) = 101583 FROM \`$DB\`.mining_polygons WHERE source = 'maus_v2'"

# The geometry against the source's own area, polygon by polygon. For tang_werner this is the
# check on the EASE-Grid inversion: a spherical rather than ellipsoidal inverse, or the wrong
# standard parallel, moves the ratio by percents to tens of percents; measured 0.993-1.005.
assert_query "every polygon's area agrees with the source's to within 2%" "
    SELECT countIf(abs(areaSpherical(geom) * 40589732.5 / area_km2 - 1) > 0.02) = 0
    FROM \`$DB\`.mining_polygons WHERE area_km2 > 0.001"
assert_query "every outline is on Earth" "
    SELECT countIf(lon < -180 OR lon > 180 OR lat < -90 OR lat > 90 OR length(geom) = 0) = 0
    FROM \`$DB\`.mining_polygons"

# The three maps draw the same mines, so each should find Bingham Canyon, the largest open pit in
# the world (40.52 N, 112.15 W), and the Carajas iron mine (6.07 S, 50.16 W).
for p in "(-112.150, 40.523) Bingham Canyon" "(-50.165, -6.070) Carajas"; do
    pt="${p%)*})"; name="${p#*) }"
    assert_query "all three sources have a polygon over $name" "
        SELECT uniqExact(source) = 3 FROM \`$DB\`.mining_polygons
        WHERE arrayExists(poly -> pointInPolygon($pt, poly), geom)"
done

monitor_finish
