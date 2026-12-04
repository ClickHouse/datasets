-- Small, medium and large objects, by COCO's own definition: an area under 32 x 32 pixels is
-- small, under 96 x 96 medium, anything bigger large. AP_S, AP_M and AP_L in every detection
-- paper are average precision over exactly these three groups.
--
-- The area is the mask's, not the box's - which is how the evaluation measures it too.
SELECT
    multiIf(area < 32 * 32, 'small', area < 96 * 96, 'medium', 'large') AS size,
    count() AS objects,
    round(100 * count() / sum(count()) OVER (), 1) AS pct,
    round(avg(bbox[3] / nullIf(bbox[4], 0)), 2) AS avg_aspect_w_over_h
FROM coco_annotations
WHERE NOT iscrowd
GROUP BY size
ORDER BY min(area);
