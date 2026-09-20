-- Mobile cell towers at a known position, keyed the way a handset identifies one: country, network,
-- area and cell. The companion to the Wi-Fi table - the other half of how a device locates itself
-- without GPS.
ATTACH TABLE datasets.mylnikov_cells UUID 'cfdf9974-a514-56b5-9ed8-83a98e2ad7c1'
(
    mercator_x UInt32 MATERIALIZED 0xFFFFFFFF * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 0xFFFFFFFF * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    id UInt64,
    data_source Int16,               -- upstream's own source marker; -1 throughout the 2019 dump
    radio_type LowCardinality(String),  -- GSM, UMTS, WCDM, LTE, CDMA
    mcc UInt16,                      -- mobile country code
    mnc UInt16,                      -- mobile network code
    lac UInt32,                      -- location area code
    cellid UInt64,
    lat Float64,
    lon Float64,
    `range` UInt32,                  -- the position's stated accuracy, in metres
    created DateTime,
    updated DateTime
)
ENGINE = MergeTree
ORDER BY (mcc, mnc, lac, cellid)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
