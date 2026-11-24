#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

assert_query "the cameras API's sites are loaded" "SELECT count() > 1000 FROM \`$DB\`.phenocam_cameras"
assert_query "the archive's inventory is loaded and current" "
    SELECT count() > 2000000 AND max(date) >= today() - 3 FROM \`$DB\`.phenocam_daily_counts"

# The check against the source's own count, which is the one that catches a partial load: row
# counts and date ranges are all satisfied by a fraction of the archive. Days older than three
# days, so the daily update has had its chance; 99.5% because a few days have counts with no
# file behind them (the loader remembers those as short - see lib.sh).
assert_query "the images are the archive's count, RGB and IR, to within 0.5%" "
    WITH (SELECT sum(rgb_count + ir_count) FROM \`$DB\`.phenocam_daily_counts WHERE date < today() - 3) AS src,
         (SELECT count() FROM \`$DB\`.phenocam_images WHERE local_time < toDateTime(today() - 3)) AS got
    SELECT got >= src * 0.995 AND got <= src * 1.001"
assert_query "every site with images in the inventory has images in the table" "
    SELECT count() = 0 FROM (SELECT DISTINCT site FROM \`$DB\`.phenocam_daily_counts
                             WHERE rgb_count > 0 AND date < today() - 3)
    WHERE site NOT IN (SELECT DISTINCT site FROM \`$DB\`.phenocam_images)"
assert_query "new images arrive" "
    SELECT max(local_time) >= now() - INTERVAL 3 DAY FROM \`$DB\`.phenocam_images"

# No image twice - the loader skips by file name, and this is what proves it.
assert_unique phenocam_images "site, infrared, file" "no image is loaded twice"

assert_query "every recent row is a JPEG and its length is recorded" "
    SELECT countIf(substring(image, 1, 2) != unhex('FFD8') OR length(image) != bytes) = 0
    FROM \`$DB\`.phenocam_images WHERE local_time >= now() - INTERVAL 30 DAY"
assert_query "the frame size is read from nearly every image" "
    SELECT countIf(width = 0) < count() * 0.001 FROM \`$DB\`.phenocam_images"
assert_query "file names agree with the columns they were parsed into" "
    SELECT countIf(file != concat(site, if(infrared, '_IR_', '_'), formatDateTime(local_time, '%Y_%m_%d_%H%i%S'), '.jpg')) = 0
    FROM \`$DB\`.phenocam_images"
# Standard time all year: a settings file's offset never moves for daylight saving, so an image
# in July carries the same offset as one in January at the same site.
assert_query "UTC offsets are standard time, the same summer and winter" "
    SELECT count() = 0 FROM (
        SELECT site, uniqExact(utc_offset) AS u FROM \`$DB\`.phenocam_images
        WHERE utc_offset IS NOT NULL AND local_time >= now() - INTERVAL 400 DAY GROUP BY site HAVING u > 1)"
assert_query "infrared exposures are a substantial share of recent images" "
    SELECT countIf(infrared) > count() * 0.2 FROM \`$DB\`.phenocam_images WHERE local_time >= now() - INTERVAL 30 DAY"

monitor_finish
