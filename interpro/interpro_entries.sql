-- Every InterPro entry: integrated families, domains, repeats and sites, from entry.list, with the
-- short names of short_names.dat.
ATTACH TABLE datasets.interpro_entries UUID 'a3f3ce80-afad-5e62-baee-e10f6ec64ad9'
(
    accession String COMMENT 'IPR000001',
    type LowCardinality(String),
    name String,
    short_name String
)
ENGINE = MergeTree
ORDER BY accession
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
