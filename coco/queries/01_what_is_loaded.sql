-- What is loaded: images per split, with their size, and the annotations each split carries.
SELECT
    split,
    count() AS images,
    formatReadableSize(sum(length(image))) AS image_bytes,
    countIf(components = 1) AS greyscale,
    ifNull((SELECT count() FROM coco_annotations AS a WHERE a.split = i.split), 0) AS objects,
    ifNull((SELECT count() FROM coco_captions AS c WHERE c.split = i.split), 0) AS captions
FROM coco_images AS i
GROUP BY split
ORDER BY images DESC;
