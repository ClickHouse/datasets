-- The amino-acid sequence of every STRING protein, from protein.sequences.v12.0.fa.gz.
ATTACH TABLE datasets.string_sequences UUID '791b6bf9-b460-57be-9d2c-96f78102e847'
(
    tax_id UInt32,
    protein_id String,
    sequence_md5 FixedString(16),
    sequence String CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY (tax_id, protein_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 2592000;
