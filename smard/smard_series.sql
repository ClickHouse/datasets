-- Every series of the three SMARD tables: its unit, its original title and the regions that have it.
ATTACH TABLE datasets.smard_series UUID '178c1ccf-d032-56fb-99ce-e19dd767d295'
(
    module_id UInt32,                           -- SMARD's id, as its download form uses it
    table LowCardinality(String),               -- smard, smard_capacity or smard_costs
    category LowCardinality(String),
    series LowCardinality(String),
    partner LowCardinality(String),
    unit LowCardinality(String),                -- MWh, MW, €, €/MWh
    category_title String,                      -- SMARD's own English names
    series_title String,
    regions Array(LowCardinality(String)),
    updated_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY module_id
SETTINGS disk = 'datasets', refresh_parts_interval = 300;
