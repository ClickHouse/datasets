-- One image, with everything the release says about it: its objects, its captions and its
-- stuff. Then pull the JPEG itself out, byte for byte as published:
--
--     SELECT image FROM coco_images WHERE id = 139 INTO OUTFILE '000000000139.jpg' FORMAT RawBLOB
SELECT
    i.file_name, i.width, i.height, i.coco_url,
    (SELECT groupArray(c.name) FROM coco_annotations AS a
       INNER JOIN coco_categories AS c ON c.source = 'instances' AND c.id = a.category_id
       WHERE a.image_id = 139) AS objects,
    (SELECT groupArray(caption) FROM coco_captions WHERE image_id = 139) AS captions,
    (SELECT groupArray(c.name) FROM coco_stuff AS s
       INNER JOIN coco_categories AS c ON c.source = 'stuff' AND c.id = s.category_id
       WHERE s.image_id = 139) AS stuff
FROM coco_images AS i
WHERE i.id = 139;
