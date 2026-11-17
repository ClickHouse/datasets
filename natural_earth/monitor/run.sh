#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_min_rows natural_earth 280000
assert_query "all 206 layers are catalogued" "
    SELECT count() >= 206 FROM \`$DB\`.natural_earth_layers FINAL"
assert_query "all three scales are present" "
    SELECT arraySort(groupUniqArray(scale)) = ['10m', '110m', '50m'] FROM \`$DB\`.natural_earth"

# The catalogue is written from what the parser read, so it and the table have to agree. This is
# what catches a layer whose features failed to insert while its catalogue row went in.
assert_query "the catalogue counts what the table holds" "
    SELECT countIf(c.features != a.n) = 0
    FROM \`$DB\`.natural_earth_layers AS c FINAL
    INNER JOIN (SELECT scale, layer, count() AS n FROM \`$DB\`.natural_earth GROUP BY scale, layer) AS a
        ON a.scale = c.scale AND a.layer = c.layer"

# The headline layer at the scale everyone starts with. 177 features is what v5.1.2 ships - more
# than the UN recognises, because Natural Earth maps dependencies and disputed areas separately.
assert_query "the 110m countries layer is complete" "
    SELECT count() = 177 FROM \`$DB\`.natural_earth WHERE scale = '110m' AND layer = 'admin_0_countries'"
assert_query "countries keep their 168 attributes" "
    SELECT min(length(properties)) >= 160 FROM \`$DB\`.natural_earth
    WHERE scale = '110m' AND layer = 'admin_0_countries'"
assert_query "that layer really does mix Polygon and MultiPolygon" "
    SELECT uniqExact(geometry_type) = 2 FROM \`$DB\`.natural_earth
    WHERE scale = '110m' AND layer = 'admin_0_countries'"

# Geometry sanity. Everything is in degrees, so a shape outside the globe means a coordinate pair
# was read the wrong way round somewhere.
assert_query "every area has at least one ring" "
    SELECT countIf(length(geom) = 0) = 0 FROM \`$DB\`.natural_earth
    WHERE geometry_type IN ('Polygon', 'MultiPolygon')"
assert_query "every point is on Earth" "
    SELECT countIf(abs(geom.Point.1) > 180 OR abs(geom.Point.2) > 90) = 0
    FROM \`$DB\`.natural_earth WHERE geometry_type IN ('Point', 'MultiPoint')"

# The join the dataset exists to make possible. Note `geom.MultiPolygon` and not a cast: see the
# note in natural_earth.sql - a cast is resolved for the whole column and this one holds every
# shape at once, so it fails; the subcolumn is per row.
assert_query "point-in-polygon puts Paris in France" "
    SELECT count() = 1 FROM \`$DB\`.natural_earth
    WHERE scale = '110m' AND layer = 'admin_0_countries' AND name = 'France'
      AND arrayExists(poly -> pointInPolygon((2.33, 48.86), poly), geom.MultiPolygon)"

monitor_finish
