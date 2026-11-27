-- The GO terms InterPro assigns to its entries (interpro2go): any protein matching the entry gets
-- the term. Joins to go_terms on go_id.
ATTACH TABLE datasets.interpro_go UUID '1447f05b-f3d1-5235-b23b-ef6ade4819ed'
(
    interpro_accession String,
    go_id String,
    go_name String
)
ENGINE = MergeTree
ORDER BY (interpro_accession, go_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
