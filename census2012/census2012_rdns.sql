-- The reverse DNS of the whole IPv4 space, 10.5 billion lookups. Most of them failed - an address
-- with no PTR record is the norm - so `error` carries the libevent evdns code and `name` is empty.
ATTACH TABLE datasets.census2012_rdns UUID 'ab98907a-92a5-59ee-8d4d-f719dee736b1'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    name String,                             -- the PTR, empty when the lookup did not return one
    error UInt8                              -- libevent evdns.h: 0 none, 1 format, 2 serverfailed,
                                             -- 3 notexist, 4 notimpl, 5 refused, 65 truncated,
                                             -- 66 unknown, 67 timeout, 68 shutdown, 69 cancel, 70 nodata
)
ENGINE = MergeTree
PARTITION BY toUInt8(bitShiftRight(toUInt32(ip), 24))
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
