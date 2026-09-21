-- Nmap OS fingerprints for 80 million addresses: how each stack answered a set of crafted probes,
-- in Nmap's own fingerprint syntax with newlines replaced by commas. Feed one to Nmap's
-- nmap-os-db to get a guess at the operating system.
ATTACH TABLE datasets.census2012_tcpip_fingerprints UUID '7c1d07e5-8c13-5329-bf54-a9c6cbdc8b05'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    fingerprint String                       -- 'SCAN(V=6.01%E=4%D=9/5...),SEQ(...),OPS(...),WIN(...)'
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the table is ordered by ip, so a /8 is already one range of it
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
