-- The licence of every image. Each photograph keeps the Creative Commons licence its Flickr
-- owner chose, so a set of COCO images is a set of licences - and most of them are
-- non-commercial.
SELECT l.name, l.url, count() AS images, round(100 * count() / sum(count()) OVER (), 1) AS pct
FROM coco_images AS i
INNER JOIN coco_licenses AS l ON l.id = i.license
GROUP BY l.name, l.url
ORDER BY images DESC;
