-- Which categories appear in the same image far more often than chance would have it. Lift is
-- the observed share of images having both, over the share expected if they were independent.
WITH pairs AS (
    SELECT image_id, groupUniqArray(category_id) AS cats
    FROM coco_annotations
    GROUP BY image_id
),
(SELECT count() FROM pairs) AS n
SELECT
    ca.name AS a, cb.name AS b, both,
    round(both * n / (fa.images * fb.images), 1) AS lift
FROM (
    SELECT x AS a, y AS b, count() AS both
    FROM pairs ARRAY JOIN cats AS x ARRAY JOIN cats AS y
    WHERE x < y
    GROUP BY a, b
    HAVING both >= 200
) AS p
INNER JOIN (SELECT category_id, uniqExact(image_id) AS images FROM coco_annotations GROUP BY category_id) AS fa ON fa.category_id = p.a
INNER JOIN (SELECT category_id, uniqExact(image_id) AS images FROM coco_annotations GROUP BY category_id) AS fb ON fb.category_id = p.b
INNER JOIN coco_categories AS ca ON ca.source = 'instances' AND ca.id = p.a
INNER JOIN coco_categories AS cb ON cb.source = 'instances' AND cb.id = p.b
ORDER BY lift DESC
LIMIT 1000;
