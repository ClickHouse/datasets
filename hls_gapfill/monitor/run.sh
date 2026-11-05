#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "all 7,851 chips are loaded" "SELECT count() = 7851 FROM \`$DB\`.hls_gapfill_chips"
assert_query "no chip is loaded twice" "SELECT uniqExact(chip_id) = count() FROM \`$DB\`.hls_gapfill_chips"
assert_query "the split is the source's 6,231 / 1,620" "
    SELECT countIf(split = 'train') = 6231 AND countIf(split = 'validate') = 1620
    FROM \`$DB\`.hls_gapfill_chips"
assert_query "all 20,048 cloud masks are loaded" "SELECT count() = 20048 FROM \`$DB\`.hls_gapfill_cloud_masks"
assert_query "no cloud mask is loaded twice" "
    SELECT uniqExact(mask_id) = count() FROM \`$DB\`.hls_gapfill_cloud_masks"

# Both rasters at the size the source publishes, and a masked copy exactly where there should
# be one: the authors pre-masked the validation set only.
assert_query "every chip carries its imagery, at the size the source publishes" "
    SELECT countIf(length(image) != 1808174) = 0 FROM \`$DB\`.hls_gapfill_chips"
assert_query "only the validation chips carry a masked copy" "
    SELECT countIf(split = 'validate' AND length(masked_image) != 1808174) = 0
       AND countIf(split = 'train' AND masked_image != '') = 0
    FROM \`$DB\`.hls_gapfill_chips"
assert_query "every cloud mask is the size the source publishes" "
    SELECT countIf(length(mask) != 50588) = 0 FROM \`$DB\`.hls_gapfill_cloud_masks"
assert_query "the rasters are little-endian TIFFs" "
    SELECT countIf(substring(image, 1, 2) != 'II') = 0 FROM \`$DB\`.hls_gapfill_chips"
assert_query "the cloud masks are little-endian TIFFs" "
    SELECT countIf(substring(mask, 1, 2) != 'II') = 0 FROM \`$DB\`.hls_gapfill_cloud_masks"

# The chip ID is derived from the tie point, so "the tie point matches the id" is true by
# construction and worth nothing. What is worth something is that the tie point lands exactly
# on the grid - intDiv would silently round an off-grid corner into the wrong cell - and that
# the source's own catalogue coordinates, which are independent of the raster, agree with it.
assert_query "every tie point lands exactly on the 6,720 m grid" "
    SELECT countIf(albers_x != -2356095 + grid_col * 6720 OR albers_y != 3172605 - grid_row * 6720) = 0
    FROM \`$DB\`.hls_gapfill_chips"
assert_query "the tie point is still at byte 1717 of the image" "
    SELECT countIf(toInt32(reinterpretAsFloat64(substring(image, 1717, 8))) != albers_x) = 0
    FROM \`$DB\`.hls_gapfill_chips"
# 1.6 mm round trip, 30 m pixels: anything over 50 m means the id and the raster have parted.
assert_query "the catalogue's own coordinates agree with each raster's tie point" "
    WITH 6378137.0 AS a, 0.60290276906576012 AS n, 1.3491820315609704 AS C,
         9928937.0042487811 AS rho0, 1.9955310874809387 AS qp,
         albers_x + 3360 AS cx, albers_y - 3360 AS cy,
         sqrt(cx * cx + (rho0 - cy) * (rho0 - cy)) AS rho,
         asin(greatest(-1, least(1, ((C - rho * rho * n * n / (a * a)) / n) / qp))) AS beta,
         degrees(beta + 0.0022392088734775406 * sin(2 * beta)
                      + 0.0000028830840012083462 * sin(4 * beta)
                      + 0.0000000050331827375871745 * sin(6 * beta)) AS tie_lat,
         -96.0 + degrees(atan2(cx, rho0 - cy)) / n AS tie_lon
    SELECT countIf(greatest(abs(lat - tie_lat), abs(lon - tie_lon)) * 111320 > 50) = 0
    FROM \`$DB\`.hls_gapfill_chips"
# The training half of the source is correctly filed. If that ever stops being true the
# derivation above is still right, but it is worth knowing.
assert_query "every training chip is published under its own name" "
    SELECT countIf(source_filename != chip_id) = 0
    FROM \`$DB\`.hls_gapfill_chips WHERE split = 'train'"
assert_query "every chip is in the contiguous United States" "
    SELECT countIf(lat < 24 OR lat > 50 OR lon < -125 OR lon > -66) = 0 FROM \`$DB\`.hls_gapfill_chips"

assert_query "every chip is 224 by 224 at 30 metres" "
    SELECT countIf(width != 224 OR height != 224 OR resolution_m != 30) = 0 FROM \`$DB\`.hls_gapfill_chips"
assert_query "every chip has eighteen bands and parallel statistics" "
    SELECT countIf(length(band_names) != 18 OR length(band_min) != 18
                OR length(band_max) != 18 OR length(band_mean) != 18) = 0
    FROM \`$DB\`.hls_gapfill_chips"
assert_query "band statistics bracket the mean" "
    SELECT countIf(arrayExists((lo, m, hi) -> m < lo OR m > hi, band_min, band_mean, band_max)) = 0
    FROM \`$DB\`.hls_gapfill_chips"
# These chips were selected for being clear, and the catalogue agrees: na_count is 0 throughout.
# If either stops being 0 the band statistics above are averages over a fill value.
assert_query "no chip contains the source's -9999 fill" "
    SELECT sum(nodata_samples) = 0 AND sum(na_count) = 0 FROM \`$DB\`.hls_gapfill_chips"

# Three dates in order, inside the 2022 growing season the source says it sampled.
assert_query "every chip has three dates, in order, in 2022" "
    SELECT countIf(length(image_dates) != 3
                OR NOT (image_dates[1] < image_dates[2] AND image_dates[2] < image_dates[3])
                OR image_dates[1] < '2022-03-01' OR image_dates[3] > '2022-09-30') = 0
    FROM \`$DB\`.hls_gapfill_chips"
assert_query "the catalogue's quality counts are three per chip and within the raster" "
    SELECT countIf(length(valid_pixels) != 3 OR length(bad_pct) != 3
                OR arrayExists(v -> v > 50176, valid_pixels)) = 0
    FROM \`$DB\`.hls_gapfill_chips"

# The masked copies: nothing blanked in training, something blanked in every validation chip,
# and all seven non-empty combinations of the three dates present, as the source describes.
assert_query "nothing is blanked in the training chips" "
    SELECT countIf(arraySum(masked_pixels) != 0) = 0
    FROM \`$DB\`.hls_gapfill_chips WHERE split = 'train'"
assert_query "every validation chip has something blanked" "
    SELECT countIf(arraySum(masked_pixels) = 0) = 0
    FROM \`$DB\`.hls_gapfill_chips WHERE split = 'validate'"
assert_query "all seven combinations of masked dates occur" "
    SELECT uniqExact(arrayMap(v -> v > 0, masked_pixels)) = 7
    FROM \`$DB\`.hls_gapfill_chips WHERE split = 'validate'"

# The cloud masks, against their own catalogue.
assert_query "the catalogue's cloud fraction is what the raster holds" "
    SELECT countIf(abs(cloud_pct - cloud_pixels / 50176.0) > 0.000001) = 0
    FROM \`$DB\`.hls_gapfill_cloud_masks"
assert_query "the variant is 0 to 5, and never a time step" "
    SELECT countIf(variant > 5) = 0 FROM \`$DB\`.hls_gapfill_cloud_masks"
assert_query "every cloud mask sits on the grid its name encodes" "
    SELECT countIf(albers_x != -2356095 + grid_col * 6720 OR albers_y != 3172605 - grid_row * 6720
                OR chip_id != concat('chip_', leftPad(toString(grid_row), 3, '0'), '_',
                                              leftPad(toString(grid_col), 3, '0'))) = 0
    FROM \`$DB\`.hls_gapfill_cloud_masks"
assert_query "the cloud masks are binary" "
    SELECT countIf(arrayExists(x -> x > 1, reinterpret(substring(mask, 413), 'Array(UInt8)'))) = 0
    FROM (SELECT mask FROM \`$DB\`.hls_gapfill_cloud_masks ORDER BY mask_id LIMIT 300)"
# The published (training) masks are bimodal and weighted towards near-total cover: 30% of them
# blank 90% of the chip or more, against 11% under 10%. The validation masks, which were
# equalised across the ten bins and never published, would be flat.
assert_query "the training cloud masks are skewed towards near-total cover" "
    SELECT quantile(0.5)(cloud_pct) > 0.5
       AND countIf(cloud_pct >= 0.9) > 2 * countIf(cloud_pct < 0.1)
    FROM \`$DB\`.hls_gapfill_cloud_masks"

# A spot check that the stored statistics describe the stored pixels.
assert_query "the band statistics match the imagery they came from" "
    SELECT countIf(abs(band_mean[1] - arrayAvg(arrayMap(p -> samples[p * 18 + 1], range(50176)))) > 0.01) = 0
    FROM (SELECT band_mean, reinterpret(substring(image, 1839), 'Array(Int16)') AS samples
          FROM \`$DB\`.hls_gapfill_chips ORDER BY chip_id LIMIT 100)"
assert_query "the near infrared is brighter than the red in all three observations" "
    SELECT avg(band_mean[4]) > avg(band_mean[3])
       AND avg(band_mean[10]) > avg(band_mean[9])
       AND avg(band_mean[16]) > avg(band_mean[15])
    FROM \`$DB\`.hls_gapfill_chips"

monitor_finish
