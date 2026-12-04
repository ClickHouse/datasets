-- How often each of the 17 person keypoints is labelled and visible. Visibility is the third
-- value of each triple: 0 not labelled, 1 labelled but hidden, 2 visible. The face and the
-- shoulders are seen most; the ankles least, because people are so often cut off at the frame.
WITH (SELECT keypoints FROM coco_categories WHERE source = 'instances' AND name = 'person') AS names
SELECT
    names[k] AS keypoint,
    countIf(keypoints[3 * k] = 2) AS visible,
    countIf(keypoints[3 * k] = 1) AS hidden,
    countIf(keypoints[3 * k] = 0) AS not_labelled
FROM coco_annotations
ARRAY JOIN range(1, 18) AS k
WHERE category_id = 1 AND num_keypoints > 0
GROUP BY k, keypoint
ORDER BY k;
