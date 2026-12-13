-- Crowd annotations: one run-length mask over a mass of objects too dense to outline one by one.
-- The evaluation ignores detections that land on a crowd rather than counting them as false
-- positives. Which categories get crowds, and how much of the image they cover.
SELECT
    c.name,
    count() AS crowds,
    round(avg(a.area / (a.rle_size[1] * a.rle_size[2])) * 100, 1) AS avg_pct_of_image
FROM coco_annotations AS a
INNER JOIN coco_categories AS c ON c.source = 'instances' AND c.id = a.category_id
WHERE a.iscrowd
GROUP BY c.name
ORDER BY crowds DESC
LIMIT 1000;
