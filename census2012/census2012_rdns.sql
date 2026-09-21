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
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the table is ordered by ip, so a /8 is already one range of it
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
