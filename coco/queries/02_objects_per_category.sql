-- The 80 object categories by how often they occur, and on how many images.
--
-- The distribution is the first thing to know about COCO: person alone is about 30% of all
-- objects, and the long tail is why per-category average precision, not overall accuracy, is
-- the number papers report.
SELECT
    c.supercategory,
    c.name,
    count() AS objects,
    uniqExact(a.image_id) AS images,
    round(100 * count() / sum(count()) OVER (), 2) AS pct_of_objects
FROM coco_annotations AS a
INNER JOIN coco_categories AS c ON c.source = 'instances' AND c.id = a.category_id
GROUP BY c.supercategory, c.name
ORDER BY objects DESC;
