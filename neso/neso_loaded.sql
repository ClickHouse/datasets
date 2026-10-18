-- The load ledger: one row per published file.
--
-- The demand data is a CSV per calendar year and the generation mix is a single file, so there
-- are 26-odd rows here and each is a whole unit of work. `rows` comes from query_log rather than
-- from the loader, so the monitor has two independent counts of the same insert to reconcile -
-- which is what catches an insert that returned having written nothing.
ATTACH TABLE datasets.neso_loaded UUID '6ef8b42c-028c-53d7-8ba9-e82ade16ab76'
(
    resource LowCardinality(String),            -- 'demand' or 'generation_mix'
    year UInt16,                                -- 0 for the generation mix, which is one file
    rows UInt64,
    source_rows UInt64,                         -- lines in the CSV, before NA was dropped
    bytes UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (resource, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
