#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`.openfoodfacts_images"
I="\`$DB\`.openfoodfacts_images_index"

# One row per image. A repeat means an insert ran twice for the same files - the failure mode
# the deterministic query ids and drop_parts_of exist to prevent.
assert_query "one row per (code, imgid)" "SELECT count() = uniqExact(code, imgid) FROM $T"

# Complete, once a pass has finished: the latest index that a run got all the way through, against
# the table. Images deleted upstream stay in the table, so this is >=, with a little slack for
# keys the bucket listed but no longer served.
complete="$(ch_query "SELECT count() FROM $I FINAL WHERE units_failed = 0")"
if [ "$complete" != 0 ]; then
    assert_query "every image of the last complete index is loaded" "
        SELECT (SELECT count() FROM $T) >= 0.999 * (SELECT images FROM $I FINAL WHERE units_failed = 0 ORDER BY last_modified DESC LIMIT 1)"
    # The bucket is synchronised monthly. Two months of slack before calling the update stalled.
    assert_query "the index is recent" "
        SELECT max(last_modified) >= now() - INTERVAL 62 DAY FROM $I FINAL WHERE units_failed = 0"
else
    log "backfill in progress: $(printf "%'d" "$(table_rows openfoodfacts_images)") images so far"
fi

# What was loaded is what it claims to be. On one barcode range only - the blobs are terabytes,
# and an error in the loader would show everywhere, not in one place.
assert_query "sizes match the blobs" "
    SELECT count() > 1000 AND countIf(bytes != length(image) OR thumbnail_bytes != length(thumbnail)) = 0
    FROM $T WHERE code >= '3017' AND code < '3018'"
assert_query "the images are JPEGs" "
    SELECT countIf(bytes > 0 AND NOT startsWith(image, unhex('FFD8FF'))) = 0
       AND countIf(thumbnail_bytes > 0 AND NOT startsWith(thumbnail, unhex('FFD8FF'))) = 0
    FROM $T WHERE code >= '3017' AND code < '3018'"

# Metadata and OCR come from separate places - the products table and the Vision files - and
# either could silently stop arriving. Shares measured on the first unit (301, 16,921 images):
# 99.99% matched a product, 99.6% had OCR text.
assert_query "images are matched to their products" "
    SELECT countIf(product_code != '') / count() > 0.95 FROM $T"
assert_query "images carry OCR" "
    SELECT countIf(ocr_text != '') / count() > 0.85 FROM $T"
assert_query "originals are present" "
    SELECT countIf(bytes > 0) / count() > 0.99 FROM $T"

monitor_finish
