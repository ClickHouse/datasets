-- Vessel names as they were broadcast, from AIS static and voyage data reports (message types 5
-- and 24). One row per report rather than one per vessel: a ship announces its name repeatedly,
-- and the name can change over its life, so this is a history and not a lookup table.
--
-- Join it to `ais_positions` on `mmsi` to put names on tracks - but take `argMax(name, timestamp)`
-- or `any(name)` per mmsi rather than joining row to row, since there are billions of repeats.
--
-- Not partitioned, unlike the upstream copy: no table in this collection is.
ATTACH TABLE datasets.ais_vessel_names UUID '951e20dc-0b02-572f-8f2a-ab98b6b2ab79'
(
    timestamp DateTime,
    mmsi UInt32,
    msg_type UInt8 COMMENT '5 static and voyage data, 24 class B static data report',
    name String CODEC(ZSTD(3))
)
ENGINE = MergeTree
ORDER BY (mmsi, timestamp)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
