-- What was generated, from what, and with which generator.
--
-- The data is not downloaded from anywhere - the benchmark ships a generator rather than files -
-- so the provenance that matters is the script's git revision and the arguments it was given.
-- The seed is inside the script and is 108.
--
--     SELECT name, rows, k, na_pct, sorted, generator_revision FROM datasets.h2o_datasets FINAL
ATTACH TABLE datasets.h2o_datasets UUID '5724892a-80e3-576f-8255-9eceff5d5cae'
(
    name String,                                -- 'G1_1e9_1e2_0_0'
    task LowCardinality(String),                -- 'groupby'
    rows UInt64,
    k UInt64,                                   -- the number of groups the generator was asked for
    na_pct UInt8,
    sorted UInt8,
    generator_revision String,                  -- the db-benchmark commit the script came from
    csv_bytes UInt64,
    generated_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(generated_at)
ORDER BY name
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
