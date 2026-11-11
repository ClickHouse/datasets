-- The 69 domains, with FAO's own description of each and the row count it declares.
--
--     SELECT code, name, rows_declared, rows_loaded FROM datasets.faostat_datasets FINAL
--     ORDER BY rows_declared DESC
--
-- `rows_declared` is from FAO's bulk catalogue and `rows_loaded` is what this copy holds. They
-- should agree; the monitor checks that they do, which is a reconciliation the source hands you
-- and most do not.
ATTACH TABLE datasets.faostat_datasets UUID 'ed9396a4-1017-5056-aa9d-f1b89d6f79b8'
(
    code LowCardinality(String),                -- 'QCL'; joins faostat_observations.dataset
    name String,                                -- 'Production: Crops and livestock products'
    topic String,
    description String,
    rows_declared UInt64,                       -- what FAO's catalogue says the file holds
    rows_loaded UInt64,
    first_year UInt16,
    last_year UInt16,
    updated Date,                               -- FAO's own release date for the domain
    bytes UInt64,                               -- the zip, as downloaded
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
