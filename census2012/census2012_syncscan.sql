-- TCP SYN and UDP port scans: 2.8 billion records covering 660 million addresses and 71 billion
-- ports tested. One row is one verdict about a set of ports, so the ports that behaved the same way
-- in one scan share a row - which is why 2.8 billion rows hold 71 billion port results.
ATTACH TABLE datasets.census2012_syncscan UUID 'c1c2077e-765d-51be-986b-4bc625f4b546'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    state Enum8('open' = 1, 'closed' = 2, 'filtered' = 3, 'unfiltered' = 4,
                'open_filtered' = 5, 'closed_filtered' = 6),
    reason LowCardinality(String),           -- 'syn-ack', 'reset', 'no-response', 'port-unreachable', ...
    proto Enum8('tcp' = 1, 'udp' = 2),
    ports Array(UInt16)                      -- the ports this verdict is about
)
ENGINE = MergeTree
PARTITION BY toUInt8(bitShiftRight(toUInt32(ip), 24))
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
