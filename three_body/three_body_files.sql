-- The loader's ledger: which upstream file each family came from, and at which revision.
ATTACH TABLE datasets.three_body_files UUID '8aac782b-6065-5e8e-a293-4f1df7dbdd73'
(
    family LowCardinality(String),
    source_file String,
    orbits UInt32,
    revision String,                        -- the sjtu-liao/three-body commit
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY family
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
