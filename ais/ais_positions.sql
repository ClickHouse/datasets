-- Ship positions from AIS, worldwide: one row per received position report. 18.6 billion of them.
--
-- Two feeds merged by the upstream pipeline: the global AISHub feed (2024-03 onwards, terrestrial
-- receivers, so coastal and inland waters rather than mid-ocean) and NOAA's US coastal archive for 2024.
-- Upstream marks them in `data_source` and has the message type in `msg_type`. The import lost both: see
-- lib.sh.
--
-- Web Mercator coordinates and a Morton-ordered key make map tiles fast, the same arrangement as
-- `planes`: `mercator_x` and `mercator_y` are MATERIALIZED, so they cost storage but let the sort
-- key be a space-filling curve over the globe, and the two minmax indexes turn a bounding box
-- into a short list of granules.
ATTACH TABLE datasets.ais_positions UUID 'ea9e4d10-8648-5131-a90a-3ee4ac7456b3'
(
    mercator_x UInt32 MATERIALIZED 4294967295 * ((lon + 180) / 360),
    mercator_y UInt32 MATERIALIZED 4294967295 * (1/2 - log(tan((least(greatest(lat, -85.0511), 85.0511) + 90) / 360 * pi())) / 2 / pi()),
    INDEX idx_x (mercator_x) TYPE minmax,
    INDEX idx_y (mercator_y) TYPE minmax,
    timestamp DateTime,
    lat Float64,
    lon Float64,
    mmsi UInt32 COMMENT 'Maritime Mobile Service Identity of the transmitter',
    sog Float32 COMMENT 'speed over ground, knots',
    cog Float32 COMMENT 'course over ground, degrees',
    heading UInt16 COMMENT 'true heading, degrees; 511 means not available',
    nav_status UInt8 COMMENT '0 under way using engine, 1 at anchor, 5 moored, 7 fishing, 15 undefined'
)
ENGINE = MergeTree
ORDER BY (mortonEncode(mercator_x, mercator_y), timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
