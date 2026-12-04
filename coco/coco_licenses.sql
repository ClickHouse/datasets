-- The eight licences the COCO images are under. Every image names one in coco_images.license.
--
--     SELECT l.name, count() AS images
--     FROM datasets.coco_images AS i JOIN datasets.coco_licenses AS l ON l.id = i.license
--     GROUP BY l.name ORDER BY images DESC
--
-- Six are Creative Commons 2.0 variants - three of them non-commercial - and the other two are
-- 'No known copyright restrictions' and 'United States Government Work'. The annotations are a
-- separate matter: they are CC BY 4.0.
ATTACH TABLE datasets.coco_licenses UUID 'dd33dc3a-05ac-5cf6-b25b-2a77084e442b'
(
    id UInt8,
    name String,
    url String
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
