-- Is this host up: 19.5 billion probes, the census's own verdict per address rather than the raw ICMP
-- result. `reason` is what convinced it, and for a host that was up it usually came with a latency.
ATTACH TABLE datasets.census2012_hostprobes UUID '28787c31-678e-5be1-8cbc-4c10bcbd1fad'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    state Enum8('up' = 1, 'down' = 2, 'unknown' = 3),
    reason LowCardinality(String),           -- 'no-response', 'echo-reply', 'reset', 'net-unreach', ...
    latency_us UInt32                        -- the '(0.32s latency)' the source appends, 0 when absent
)
ENGINE = MergeTree
PARTITION BY toUInt8(bitShiftRight(toUInt32(ip), 24))
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
