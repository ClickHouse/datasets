-- Ship positions from AIS, worldwide: one row per received position report. 18.6 billion of them.
--
-- Two feeds merged into one schema by the upstream pipeline and kept apart by `data_source`:
-- `aishub` is the global AISHub feed (2024-03 onwards, terrestrial receivers, so coastal and
-- inland waters rather than mid-ocean) and `marinecadastre` is NOAA's US coastal archive for 2024.
--
-- Web Mercator coordinates and a Morton-ordered key make map tiles fast, the same arrangement as
-- `planes`: `mercator_x` and `mercator_y` are MATERIALIZED, so they cost storage but let the sort
-- key be a space-filling curve over the globe, and the two minmax indexes turn a bounding box
-- into a short list of granules.
--
-- `mmsi` is Int64 rather than the 9 digits an MMSI is supposed to be: the feed carries malformed
-- and out-of-range identifiers and the upstream table widened the column rather than drop them.
ATTACH TABLE datasets.ais_positions UUID 'ea9e4d10-8648-5131-a90a-3ee4ac7456b3'
(
    mercator_x UInt32 MATERIALIZED 4294967295 * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 4294967295 * (1/2 - log(tan((lat + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    lat Float64,
    lon Float64,
    mmsi Int64 COMMENT 'Maritime Mobile Service Identity of the transmitter',
    sog Float64 COMMENT 'speed over ground, knots',
    cog Float32 DEFAULT 0 COMMENT 'course over ground, degrees',
    heading UInt16 DEFAULT 511 COMMENT 'true heading, degrees; 511 means not available',
    nav_status UInt8 DEFAULT 15 COMMENT '0 under way using engine, 1 at anchor, 5 moored, 7 fishing, 15 undefined',
    msg_type UInt8 DEFAULT 0 COMMENT 'AIS message type: 1/2/3 position report, 18/19 class B',
    data_source LowCardinality(String) DEFAULT 'aishub'
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
