-- The code lists: what every dimension value means, in English.
--
-- Eurostat's dimension values are codes - `geo` of 'EA19' is the nineteen-member euro area,
-- `na_item` of 'B1GQ' is gross domestic product at market prices, `coicop` of 'CP0111' is bread
-- and cereals. The code lists are published as SDMX and are shared across datasets, so this is
-- one table for the whole collection rather than one per dataset.
--
--     SELECT code, label FROM datasets.eurostat_codes WHERE dimension = 'geo' ORDER BY code
--
-- Unlike the BLS and Federal Reserve datasets beside it, a code list here means the same thing
-- everywhere: `unit` is one vocabulary for all eight thousand datasets. So the join is on
-- dimension and code alone and does not need the dataset.
ATTACH TABLE datasets.eurostat_codes UUID '95ec0d51-cf84-5bcd-8480-7d4277e64340'
(
    dimension LowCardinality(String),           -- 'geo', 'unit', 'na_item', 'nace_r2', ...
    code String,
    label String
)
ENGINE = MergeTree
ORDER BY (dimension, code)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
