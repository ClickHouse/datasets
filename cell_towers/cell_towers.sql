-- OpenCelliD: cell towers of the world (GSM, UMTS, LTE, CDMA, NR) with coordinates.
ATTACH TABLE datasets.cell_towers UUID 'c79c80f4-3793-57c3-9316-6743c6752c1c'
(
    radio Enum8('' = 0, 'CDMA' = 1, 'GSM' = 2, 'LTE' = 3, 'NR' = 4, 'UMTS' = 5),
    mcc UInt16,
    net UInt16,
    area UInt16,
    cell UInt64,
    unit Int16,
    lon Float64,
    lat Float64,
    range UInt32,
    samples UInt32,
    changeable UInt8,
    created DateTime,
    updated DateTime,
    averageSignal UInt8
)
ENGINE = MergeTree
ORDER BY (radio, mcc, net, created)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = 1073741824, refresh_parts_interval = 60;
