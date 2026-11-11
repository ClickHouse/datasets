-- One row per series: the composite key taken apart into its dimensions.
--
-- Eurostat identifies a row of a dataset by the values of that dataset's dimensions, joined with
-- commas - 'A,CLV05_MEUR,B1G,AL' is annual, chained 2005 million euro, gross value added,
-- Albania. The dimensions differ by dataset, and there are some two hundred of them across the
-- collection, so they are a map rather than columns.
--
--     -- Every series of one dataset for one country, whatever its other dimensions.
--     SELECT series, dims FROM datasets.eurostat_series
--     WHERE dataset = 'NAMA_10_GDP' AND dims['geo'] = 'DE'
--
-- The keys are Eurostat's own dimension names in lower case - `geo`, `unit`, `na_item`, `freq`,
-- `s_adj`, `coicop`, `nace_r2` - and each value resolves in eurostat_codes under that dimension.
-- `freq` is a dimension here as well as being implied by the period, and the two can disagree in
-- a dataset that publishes several frequencies.
ATTACH TABLE datasets.eurostat_series UUID 'b543976b-6781-572c-9561-3668cf028d0a'
(
    dataset LowCardinality(String),
    series String,                              -- joins eurostat_observations
    dims Map(LowCardinality(String), String)
)
ENGINE = MergeTree
ORDER BY (dataset, series)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
