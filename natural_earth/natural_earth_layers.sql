-- What is in `natural_earth`. 206 layers across three scales is too many to find your way around
-- by guessing, and the attributes differ layer by layer, so this is the index: one row per layer
-- and scale, with its geometry type, how many features it has, and every attribute key it uses.
-- Written by the loader from what it actually read, not from a hand-kept list.
ATTACH TABLE datasets.natural_earth_layers UUID '04bf1d5d-d530-500a-ba0a-0f1b629cee8f'
(
    scale LowCardinality(String),
    layer LowCardinality(String),
    geometry LowCardinality(String) COMMENT 'The geometry type the layer is made of, as the source names it. Where a layer mixes the singular and plural forms this is the plural one, which is how the rows are stored',
    features UInt32 COMMENT 'How many features the layer holds at this scale',
    property_keys Array(String) COMMENT 'Every attribute key seen in the layer, sorted. The countries layer has 168 of them',
    bytes UInt64 COMMENT 'Size of the source GeoJSON file',
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (scale, layer)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
