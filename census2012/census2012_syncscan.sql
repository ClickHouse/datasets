-- TCP SYN and UDP port scans: 2.8 billion records covering 660 million addresses and 71 billion
-- ports tested. One row is one verdict about a set of ports, so the ports that behaved the same way
-- in one scan share a row - which is why 2.8 billion rows hold 71 billion port results.
ATTACH TABLE datasets.census2012_syncscan UUID 'c1c2077e-765d-51be-986b-4bc625f4b546'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    -- Not an enum. Nmap's states are a closed set, but these logs were written by 420,000 devices
    -- appending concurrently and the set does not hold: alongside 'open', 'closed' and 'filtered'
    -- there is 'filterd', and there is 'opetered', 'ope18', 'filtereiltered', 'filtered_filt' and
    -- 'p' - interleaved writes, one row each. They are kept as they were written rather than
    -- costing a whole file the load.
    state LowCardinality(String),            -- 'open', 'closed', 'filtered', and the occasional mangling
    reason LowCardinality(String),           -- 'syn-ack', 'reset', 'no-response', 'port-unreachable', ...
    proto LowCardinality(String),            -- 'tcp' or 'udp', and the same splices: 'uddp', 'p'
    ports Array(UInt16)                      -- the ports this verdict is about
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the table is ordered by ip, so a /8 is already one range of it
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
