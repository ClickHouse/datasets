-- The pathway hierarchy: parent pathway contains child pathway, from ReactomePathwaysRelation.txt.
ATTACH TABLE datasets.reactome_hierarchy UUID 'b07003b6-8c6d-54a5-8d66-0e26dd4f6479'
(
    parent String,
    child String
)
ENGINE = MergeTree
ORDER BY (parent, child)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
