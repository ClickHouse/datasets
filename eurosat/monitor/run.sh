#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "all 27,000 patches are loaded" "SELECT count() = 27000 FROM \`$DB\`.eurosat"
assert_query "all ten classes are present" "SELECT uniqExact(label) = 10 FROM \`$DB\`.eurosat"

# The classes are not balanced - 3,000 / 2,500 / 2,000, not 2,700 each - and assuming otherwise
# is what made the first version of the loader reject every class it fetched. These are the
# counts the source actually has.
assert_query "each class has the count the source has" "
    SELECT count() = 0 FROM (
        SELECT label, count() AS c FROM \`$DB\`.eurosat GROUP BY label
        HAVING (label IN ('annual-crop','forest','herbaceous-vegetation','residential','sea-lake') AND c != 3000)
            OR (label IN ('highway','industrial','permanent-crop','river') AND c != 2500)
            OR (label = 'pasture' AND c != 2000))"

# The imagery is the point of the table: a row without it is a row that lost its join.
assert_query "every patch carries its image" "
    SELECT countIf(length(image) < 1000) = 0 FROM \`$DB\`.eurosat"
assert_query "the images are GeoTIFFs" "
    SELECT countIf(substring(image, 1, 2) NOT IN ('II', 'MM')) = 0 FROM \`$DB\`.eurosat"
assert_query "the images are the size the source publishes" "
    SELECT avg(length(image)) BETWEEN 50000 AND 300000 FROM \`$DB\`.eurosat"

# Thirteen Sentinel-2 bands, and the five statistic arrays must stay parallel to them - a
# mismatch means the STAC parse drifted.
assert_query "every patch has thirteen bands" "
    SELECT countIf(length(band_names) != 13) = 0 FROM \`$DB\`.eurosat"
assert_query "the band statistic arrays are parallel" "
    SELECT countIf(length(band_min) != 13 OR length(band_max) != 13
                OR length(band_mean) != 13 OR length(band_stddev) != 13) = 0
    FROM \`$DB\`.eurosat"
assert_query "band statistics bracket the mean" "
    SELECT countIf(arrayExists((lo, m, hi) -> m < lo OR m > hi, band_min, band_mean, band_max)) = 0
    FROM \`$DB\`.eurosat"

# 64x64 at 10 m, in a UTM zone - not WGS 84, which is why lat/lon are computed separately.
assert_query "every patch is 64 by 64" "
    SELECT countIf(width != 64 OR height != 64) = 0 FROM \`$DB\`.eurosat"
assert_query "the resolution is Sentinel-2's 10 metres" "
    SELECT countIf(resolution_m < 9 OR resolution_m > 11) = 0 FROM \`$DB\`.eurosat"
assert_query "the images are in UTM, not WGS 84" "
    SELECT countIf(NOT startsWith(crs, 'EPSG:326') AND NOT startsWith(crs, 'EPSG:327')) = 0
    FROM \`$DB\`.eurosat"

# EuroSAT samples 34 European countries, and "Europe" here is political rather than
# geographic: 45 patches sit at 28 N, 15.7 W, which is Gran Canaria - Spain, and the EU, but
# off the coast of Africa and well south of anything else in the set. The southern bound has to
# reach them, so it is 27 N rather than the 35 N the mainland would suggest.
assert_query "every patch is in Europe or its islands" "
    SELECT countIf(lat < 27 OR lat > 72 OR lon < -32 OR lon > 36) = 0 FROM \`$DB\`.eurosat"
assert_query "vegetation is brighter in the near infrared than in the red" "
    SELECT avg(band_mean[8]) > avg(band_mean[4]) FROM \`$DB\`.eurosat WHERE label = 'forest'"

monitor_finish
