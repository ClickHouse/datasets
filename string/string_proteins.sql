-- Every protein in STRING v12.0: 59 million proteins of 12,535 organisms, with its preferred name,
-- length and annotation. From protein.info.v12.0.txt.gz.
ATTACH TABLE datasets.string_proteins UUID 'b2702fd2-ff0b-5435-be7a-1dc46618bb32'
(
    tax_id UInt32,
    protein_id String,
    preferred_name String,
    size UInt32 COMMENT 'Length in amino acids',
    annotation String
)
ENGINE = MergeTree
ORDER BY (tax_id, protein_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
