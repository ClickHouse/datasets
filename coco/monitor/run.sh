#!/usr/bin/env bash
# runner: inline
source "$(dirname "${BASH_SOURCE[0]}")/../../lib/common.sh"
dataset_init

T="\`$DB\`"

# The release is frozen, so every count is exact: these are the lengths of the arrays in the
# source's own JSON, as of the 2017 release.
assert_query "every split has the images its image info lists" "
    SELECT groupArray((split, c)) = [('test', 40670), ('train', 118287), ('unlabeled', 123403), ('val', 5000)]
    FROM (SELECT split, count() AS c FROM $T.coco_images GROUP BY split ORDER BY split)"
assert_query "test-dev is the 20,288 images of its image info, all in test2017" "
    SELECT countIf(test_dev) = 20288 AND countIf(test_dev AND split != 'test') = 0 FROM $T.coco_images"
assert_query "image ids are unique across the splits" "
    SELECT uniqExact(id) = count() FROM $T.coco_images"

# The images are the point of the table.
# Every image is a JPEG but three, which are PNGs under .jpg names in the published zips. The
# format was read from each file's own header at load; the magic bytes of the three are checked
# here, which reads three blobs rather than 46 GB of them.
assert_query "every image is a JPEG, but for the three PNGs" "
    SELECT countIf(format = 'jpeg') = count() - 3
       AND arraySort(groupArrayIf(id, format = 'png')) = [286535, 320612, 347614]
    FROM $T.coco_images"
assert_query "the three PNGs really are PNGs" "
    SELECT countIf(substring(image, 1, 8) = unhex('89504E470D0A1A0A')) = 3
    FROM $T.coco_images WHERE id IN (286535, 320612, 347614)"
assert_query "the images are the size the source publishes" "
    SELECT sum(length(image)) BETWEEN 45e9 AND 50e9 FROM $T.coco_images"
assert_query "every image has one or three colour components" "
    SELECT countIf(components NOT IN (1, 3)) = 0 FROM $T.coco_images"
assert_query "every image names a licence that exists" "
    SELECT countIf(license NOT IN (SELECT id FROM $T.coco_licenses)) = 0 FROM $T.coco_images"
assert_query "only test2017 lacks Flickr URLs" "
    SELECT countIf(flickr_url = '' AND split != 'test') = 0 FROM $T.coco_images"

assert_query "the annotation tables have the source's counts" "
    SELECT (SELECT count() FROM $T.coco_annotations) = 896782
       AND (SELECT count() FROM $T.coco_captions) = 616767
       AND (SELECT count() FROM $T.coco_stuff) = 780259
       AND (SELECT count() FROM $T.coco_panoptic_segments) = 1386712
       AND (SELECT count() FROM $T.coco_panoptic_masks) = 123287"
assert_query "the vocabularies are 80 things, 92 stuff and 133 panoptic categories, eight licences" "
    SELECT (SELECT groupArray((source, c)) FROM (SELECT source, count() AS c FROM $T.coco_categories GROUP BY source ORDER BY source))
           = [('instances', 80), ('panoptic', 133), ('stuff', 92)]
       AND (SELECT count() FROM $T.coco_licenses) = 8"

# Every annotation must belong to an image of the split it claims.
assert_query "every object is on an image of its split" "
    SELECT count() = 0 FROM $T.coco_annotations
    WHERE (image_id, split) NOT IN (SELECT id, split FROM $T.coco_images WHERE split IN ('train', 'val'))"
assert_query "every caption, stuff region and panoptic mask is on an image of its split" "
    SELECT (SELECT count() FROM $T.coco_captions WHERE (image_id, split) NOT IN (SELECT id, split FROM $T.coco_images)) = 0
       AND (SELECT count() FROM $T.coco_stuff WHERE (image_id, split) NOT IN (SELECT id, split FROM $T.coco_images)) = 0
       AND (SELECT count() FROM $T.coco_panoptic_masks WHERE (image_id, split) NOT IN (SELECT id, split FROM $T.coco_images)) = 0"
assert_query "every annotated category is in its vocabulary" "
    SELECT (SELECT count() FROM $T.coco_annotations WHERE category_id NOT IN (SELECT id FROM $T.coco_categories WHERE source = 'instances')) = 0
       AND (SELECT count() FROM $T.coco_stuff WHERE category_id NOT IN (SELECT id FROM $T.coco_categories WHERE source = 'stuff')) = 0
       AND (SELECT count() FROM $T.coco_panoptic_segments WHERE category_id NOT IN (SELECT id FROM $T.coco_categories WHERE source = 'panoptic')) = 0"

# The two segmentation shapes are exclusive and follow iscrowd.
assert_query "ordinary objects are polygons, crowds are run-length masks" "
    SELECT countIf(iscrowd AND (length(rle_counts) = 0 OR length(polygons) > 0))
         + countIf(NOT iscrowd AND (length(polygons) = 0 OR length(rle_counts) > 0)) = 0
    FROM $T.coco_annotations"
assert_query "a crowd mask's runs add up to its size" "
    SELECT countIf(arraySum(rle_counts) != toUInt64(rle_size[1]) * rle_size[2]) = 0
    FROM $T.coco_annotations WHERE iscrowd"
assert_query "every person has 17 keypoints and nothing else has any" "
    SELECT countIf(category_id = 1 AND length(keypoints) != 51) + countIf(category_id != 1 AND length(keypoints) != 0) = 0
    FROM $T.coco_annotations"
assert_query "num_keypoints counts the labelled keypoints" "
    SELECT countIf(num_keypoints != arrayCount((v, i) -> i % 3 = 0 AND v > 0, keypoints, arrayEnumerate(keypoints))) = 0
    FROM $T.coco_annotations WHERE category_id = 1"
assert_query "boxes lie within their images" "
    SELECT countIf(a.bbox[1] + a.bbox[3] > i.width + 1 OR a.bbox[2] + a.bbox[4] > i.height + 1) = 0
    FROM $T.coco_annotations AS a INNER JOIN (SELECT id, width, height FROM $T.coco_images WHERE split IN ('train', 'val')) AS i ON i.id = a.image_id"

assert_query "every panoptic mask is a PNG" "
    SELECT countIf(substring(mask, 1, 8) != unhex('89504E470D0A1A0A')) = 0 FROM $T.coco_panoptic_masks"
assert_query "panoptic segment ids are unique within each image" "
    SELECT count() = uniqExact(image_id, id) FROM $T.coco_panoptic_segments"

monitor_finish
