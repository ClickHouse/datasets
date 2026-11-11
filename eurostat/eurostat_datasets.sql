-- The eight thousand datasets, with their titles and what each contributed.
--
-- Start here, because the hard part of Eurostat is knowing that the thing you want exists.
--
--     SELECT code, title, observations FROM datasets.eurostat_datasets FINAL
--     WHERE title ILIKE '%greenhouse gas%' ORDER BY observations DESC
--
-- `last_data_change` is Eurostat's own timestamp and is what the loader compares against to
-- decide whether to download a dataset again; `loaded_at` is when this copy was made. The two
-- together say how stale any part of the collection is.
ATTACH TABLE datasets.eurostat_datasets UUID 'c08d58c5-b447-53f1-86dd-7ca5b28d5e98'
(
    code LowCardinality(String),                -- 'NAMA_10_GDP'; joins eurostat_observations.dataset
    title String,                               -- 'GDP and main aggregates by industry'
    -- The dimension names of this dataset, in the order they appear in the composite key. This
    -- is the order to read eurostat_series.series in when splitting it by hand.
    dimensions Array(LowCardinality(String)),
    last_data_change DateTime('UTC'),
    last_structural_change DateTime('UTC'),
    series UInt32,
    observations UInt64,
    first Date32,
    last Date32,
    bytes UInt64,                               -- the compressed TSV, as downloaded
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY code
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
