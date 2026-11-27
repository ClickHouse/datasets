-- NCBI's catalogue of its BLAST databases, from the <db>-<type>-metadata.json files in
-- ftp.ncbi.nlm.nih.gov/blast/db/: description, size and update date of each - including those
-- whose sequences are not loaded (see the README).
ATTACH TABLE datasets.blast_databases UUID '60cc601f-64f7-5eea-a3b7-12004da93ee4'
(
    db String,
    molecule LowCardinality(String),
    description String,
    sequences UInt64,
    letters UInt64,
    bytes_compressed UInt64,
    volumes UInt32,
    last_updated DateTime,
    loaded Bool COMMENT 'Whether its sequences are in blast_sequences',
    fetched_at DateTime
)
ENGINE = ReplacingMergeTree(fetched_at)
ORDER BY db
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
