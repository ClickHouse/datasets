#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init
source "$DATASET_DIR/lib.sh"

assert_query "every loaded tile contributed exactly thirty-six squares" "
    SELECT count() = 0 FROM (
        SELECT tile, count() AS c FROM \`$DB\`.elevation_tiles GROUP BY tile HAVING c != 36)"
assert_query "the ledger and the table agree on how many tiles are loaded" "
    SELECT (SELECT uniqExact(tile) FROM \`$DB\`.elevation_tiles)
         = (SELECT count() FROM \`$DB\`.elevation_files FINAL)"
assert_query "no square is loaded twice" "
    SELECT count() = 0 FROM (
        SELECT tile, sub_row, sub_col, count() AS c FROM \`$DB\`.elevation_tiles
        GROUP BY tile, sub_row, sub_col HAVING c > 1)"

# The geometry. A square is 600x600 at one arc-second and a sixth of a degree on a side, and its
# centre must sit inside its own bounds - which is what catches the sub-tile arithmetic drifting.
assert_query "every square is 600 by 600 at one arc-second" "
    SELECT countIf(width != 600 OR height != 600 OR resolution_arcsec != 1) = 0
       AND countIf(length(elevation) != 360000) = 0
    FROM \`$DB\`.elevation_tiles"
assert_query "every square spans exactly a sixth of a degree" "
    SELECT countIf(abs((north - south) - 1.0/6) > 1e-9 OR abs((east - west) - 1.0/6) > 1e-9) = 0
    FROM \`$DB\`.elevation_tiles"
assert_query "every centre lies inside its own bounds" "
    SELECT countIf(lat <= south OR lat >= north OR lon <= west OR lon >= east) = 0
    FROM \`$DB\`.elevation_tiles"
assert_query "the bounds follow from the tile name and the sub-tile index" "
    SELECT countIf(abs(north - (lat_deg + 1 - sub_row / 6.0)) > 1e-9
                OR abs(west - (lon_deg + sub_col / 6.0)) > 1e-9) = 0
    FROM \`$DB\`.elevation_tiles"
assert_query "every square is on Earth" "
    SELECT countIf(lat < -90 OR lat > 90 OR lon < -180 OR lon > 180) = 0 FROM \`$DB\`.elevation_tiles"
assert_query "the sub-tile indexes are 0 to 5" "
    SELECT countIf(sub_row > 5 OR sub_col > 5) = 0 FROM \`$DB\`.elevation_tiles"

# The heights. Challenger Deep is -10,935 m and Everest 8,849 m, so nothing real lies outside a
# generous band around that - and -32768 must never reach the statistics.
assert_query "the statistics exclude the void value" "
    SELECT countIf(min_m = -32768 OR max_m = -32768) = 0 FROM \`$DB\`.elevation_tiles"
assert_query "no summary height is outside the range the planet has" "
    SELECT countIf(min_m < -12000 OR max_m > 9000) = 0 FROM \`$DB\`.elevation_tiles"
# The arrays themselves do carry source artifacts; what matters is that they are counted rather
# than mistaken for heights. If this ever became large, the composite would have changed.
assert_query "source artifacts are rare and accounted for" "
    SELECT sum(anomalous_pixels) / sum(360000) < 0.0001 FROM \`$DB\`.elevation_tiles"
assert_query "the statistics bracket each other" "
    SELECT countIf(min_m > max_m OR mean_m < min_m OR mean_m > max_m) = 0
    FROM \`$DB\`.elevation_tiles WHERE void_pixels < 360000"
assert_query "the pixel counts fit inside a square" "
    SELECT countIf(void_pixels + anomalous_pixels > 360000 OR below_sea_pixels > 360000) = 0
    FROM \`$DB\`.elevation_tiles"

# A spot check that the stored statistics describe the stored heights rather than something else.
assert_query "the statistics match the array they came from" "
    SELECT countIf(max_m != arrayMax(arrayFilter(x -> x > -12000 AND x < 9000, elevation))) = 0
    FROM (SELECT max_m, elevation FROM \`$DB\`.elevation_tiles
          WHERE void_pixels + anomalous_pixels < 360000 LIMIT 200)"

# Geography, as a last line of defence against the tiles being placed wrongly. The ocean is
# below sea level and the Himalaya are not.
assert_query "the mid-Pacific is below sea level" "
    SELECT max(max_m) < 0 FROM \`$DB\`.elevation_tiles
    WHERE lat BETWEEN -5 AND 5 AND lon BETWEEN -140 AND -135"
assert_query "the Himalaya are above 7,000 m" "
    SELECT max(max_m) > 7000 FROM \`$DB\`.elevation_tiles
    WHERE lat BETWEEN 27 AND 29 AND lon BETWEEN 86 AND 88"

log "tiles loaded: $(ch_query "SELECT count() FROM \`$DB\`.elevation_files FINAL") of 65,341"
# The extremes are qualified by the square's own mean, because a single corrupt pixel is enough
# to make max_m 8,845 m in a square off the coast of Western Australia whose mean is -4,000.
# Real high ground is surrounded by high ground; an artifact is not. Without the qualification
# these two lines report the composite's worst pixel every time instead of the planet's.
log "highest square (mean above 3,000 m): $(ch_query "
    SELECT concat(tile, ' ', toString(max_m), ' m') FROM \`$DB\`.elevation_tiles
    WHERE mean_m > 3000 ORDER BY max_m DESC LIMIT 1")"
log "deepest square (mean below -4,000 m): $(ch_query "
    SELECT concat(tile, ' ', toString(min_m), ' m') FROM \`$DB\`.elevation_tiles
    WHERE mean_m < -4000 ORDER BY min_m ASC LIMIT 1")"

monitor_finish
