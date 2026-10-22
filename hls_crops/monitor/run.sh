#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "all 3,854 chips are loaded" "SELECT count() = 3854 FROM \`$DB\`.hls_crops"
assert_query "no chip is loaded twice" "SELECT uniqExact(chip_id) = count() FROM \`$DB\`.hls_crops"
assert_query "the split is the source's 3,083 / 771" "
    SELECT countIf(split = 'training') = 3083 AND countIf(split = 'validation') = 771
    FROM \`$DB\`.hls_crops"
assert_query "all fourteen classes are in the lookup table" "
    SELECT count() = 14 AND uniqExact(value) = 14 FROM \`$DB\`.hls_crops_classes"

# Both rasters are the point of the table: a row missing one lost its join.
assert_query "every chip carries its imagery, at the size the source publishes" "
    SELECT countIf(length(image) != 1808174) = 0 FROM \`$DB\`.hls_crops"
assert_query "every chip carries its mask, at the size the source publishes" "
    SELECT countIf(length(mask) != 52124) = 0 FROM \`$DB\`.hls_crops"
assert_query "both rasters are little-endian TIFFs" "
    SELECT countIf(substring(image, 1, 2) != 'II' OR substring(mask, 1, 2) != 'II') = 0
    FROM \`$DB\`.hls_crops"

# THE TIE POINT MUST AGREE WITH THE CHIP ID. albers_x/albers_y are read out of the GeoTIFF at a
# fixed byte offset, which is only valid while every file has the same header layout; the chip id
# encodes the same position through the authors' grid - origin (-2356095, 3172605), cell 6720 m.
# If the header ever shifted, these would stop matching and every chip would be somewhere else.
assert_query "the tie point in each GeoTIFF matches the grid its name encodes" "
    SELECT countIf(albers_x != -2356095 + grid_col * 6720 OR albers_y != 3172605 - grid_row * 6720) = 0
    FROM \`$DB\`.hls_crops"
# And the same tie point must still be where the loader reads it from.
assert_query "the tie point is still at byte 1717 of the image" "
    SELECT countIf(toInt32(reinterpretAsFloat64(substring(image, 1717, 8))) != albers_x) = 0
    FROM \`$DB\`.hls_crops"

# CONUS, and nothing outside it. The grid was laid over the Crop Data Layer, which stops at the
# national border; a chip outside this box means the projection inverse has gone wrong.
assert_query "every chip is in the contiguous United States" "
    SELECT countIf(lat < 24 OR lat > 50 OR lon < -125 OR lon > -66) = 0 FROM \`$DB\`.hls_crops"

assert_query "every chip is 224 by 224 at 30 metres" "
    SELECT countIf(width != 224 OR height != 224 OR resolution_m != 30) = 0 FROM \`$DB\`.hls_crops"
assert_query "every chip has eighteen bands and parallel statistics" "
    SELECT countIf(length(band_names) != 18 OR length(band_min) != 18
                OR length(band_max) != 18 OR length(band_mean) != 18) = 0
    FROM \`$DB\`.hls_crops"
assert_query "band statistics bracket the mean" "
    SELECT countIf(arrayExists((lo, m, hi) -> m < lo OR m > hi, band_min, band_mean, band_max)) = 0
    FROM \`$DB\`.hls_crops"
# The authors discarded every chip containing a missing pixel. If that stops being true the band
# statistics above are averages over a fill value.
assert_query "no chip contains the source's -9999 fill" "
    SELECT sum(nodata_samples) = 0 FROM \`$DB\`.hls_crops"

# The mask, decoded. Fourteen counts that must add up to the pixels there are.
assert_query "the class counts cover all 50,176 pixels of every chip" "
    SELECT countIf(arraySum(class_pixels) != 50176) = 0 FROM \`$DB\`.hls_crops"
assert_query "class 0 (No Data) does not occur" "
    SELECT sum(class_pixels[1]) = 0 FROM \`$DB\`.hls_crops"
assert_query "the dominant class is the largest count" "
    SELECT countIf(class_pixels[dominant_class + 1] != arrayMax(class_pixels)) = 0
    FROM \`$DB\`.hls_crops"

# A spot check that the stored statistics describe the stored pixels rather than something else:
# recompute band 1's mean for a hundred chips straight out of the blob.
assert_query "the band statistics match the imagery they came from" "
    SELECT countIf(abs(band_mean[1] - arrayAvg(arrayMap(p -> samples[p * 18 + 1], range(50176)))) > 0.01) = 0
    FROM (SELECT band_mean, reinterpret(substring(image, 1839), 'Array(Int16)') AS samples
          FROM \`$DB\`.hls_crops ORDER BY chip_id LIMIT 100)"

# Physics, as a last line of defence against a band-order mix-up: vegetation reflects near
# infrared far harder than red, in every one of the three observations.
assert_query "the near infrared is brighter than the red in all three observations" "
    SELECT avg(band_mean[4]) > avg(band_mean[3])
       AND avg(band_mean[10]) > avg(band_mean[9])
       AND avg(band_mean[16]) > avg(band_mean[15])
    FROM \`$DB\`.hls_crops"

monitor_finish
