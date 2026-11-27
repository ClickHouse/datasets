-- The 12,535 organisms of STRING v12.0. "core" organisms have their own genome-based evidence;
-- "periphery" organisms are mostly scored by transfer. From species.v12.0.txt.
ATTACH TABLE datasets.string_species UUID 'e0e7352e-5d96-51f1-ba21-6080a75467f9'
(
    tax_id UInt32,
    string_type LowCardinality(String) COMMENT 'core or periphery',
    name String,
    official_name String COMMENT 'NCBI scientific name',
    domain LowCardinality(String) COMMENT 'Bacteria, Archaea or Eukaryota'
)
ENGINE = MergeTree
ORDER BY tax_id
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
