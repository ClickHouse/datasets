-- The FAA's engine model code book (ENGINE): what `engine_model_code` in faa_aircraft means.
--
-- FAA Aircraft Registry, Releasable Aircraft Database. Public domain (work of the US government).
ATTACH TABLE datasets.faa_engines UUID 'bd5a3660-7686-5868-a6a9-11715893f406'
(
    code String COMMENT 'Manufacturer (3) and model (2)',
    manufacturer String,
    model String,
    engine_type LowCardinality(String),
    horsepower Nullable(UInt32) COMMENT 'For piston and turboprop/turboshaft engines',
    thrust_lbf Nullable(UInt32) COMMENT 'Pounds of thrust, for jets'
)
ENGINE = MergeTree
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
