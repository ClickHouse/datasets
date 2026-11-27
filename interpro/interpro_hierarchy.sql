-- The InterPro entry hierarchy (family > subfamily, domain > subdomain), from ParentChildTreeFile.txt:
-- one row per parent-child edge.
ATTACH TABLE datasets.interpro_hierarchy UUID 'a5602bea-dad6-56f6-a871-5aaeac5d5acf'
(
    parent String,
    child String,
    depth UInt8 COMMENT 'Depth of the child in its tree; the roots are at 0'
)
ENGINE = MergeTree
ORDER BY (parent, child)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
