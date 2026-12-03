-- Every monitoring location OpenAQ knows about, from api.openaq.org/v3/locations: where it is,
-- who runs it, whether it is a reference monitor or a low-cost sensor, and the licenses its data
-- is under. `included` says whether its measurements are in openaq_measurements; the ones whose
-- recorded license forbids commercial use or redistribution are not, and `excluded_because` says
-- why. A location with no license recorded is included.
ATTACH TABLE datasets.openaq_locations UUID 'ba297ad4-00d3-5351-a32e-95cb11d66012'
(
    id UInt32,
    name String,
    locality String,
    timezone LowCardinality(String),
    country_code LowCardinality(String) COMMENT 'ISO 3166-1 alpha-2',
    country LowCardinality(String),
    owner String COMMENT 'The organisation that operates the location',
    provider LowCardinality(String) COMMENT 'The source OpenAQ ingests it from, e.g. AirNow, EEA, CPCB, AirGradient',
    provider_id UInt32,
    is_monitor Bool COMMENT 'true: a reference-grade regulatory monitor; false: an air sensor (low-cost or research)',
    is_mobile Bool,
    instruments Array(String),
    lat Nullable(Float64),
    lon Nullable(Float64),
    sensor_ids Array(UInt32),
    sensor_parameters Array(String) COMMENT 'Parallel to sensor_ids',
    sensor_units Array(String) COMMENT 'Parallel to sensor_ids',
    license_ids Array(UInt32) COMMENT 'openaq_licenses.id',
    license_names Array(String),
    datetime_first Nullable(DateTime('UTC')),
    datetime_last Nullable(DateTime('UTC')),
    included Bool COMMENT 'Whether this location''s measurements are loaded into openaq_measurements',
    excluded_because String COMMENT 'Empty when included'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
