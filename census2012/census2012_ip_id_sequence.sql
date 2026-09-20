-- How predictable each host's IP ID counter is, for 75 million addresses. Nmap's classification:
-- an 'Incremental' host leaks its traffic volume to anyone who can probe it, which is what makes
-- idle scanning possible; 'All zeros' and 'Randomized' do not.
ATTACH TABLE datasets.census2012_ip_id_sequence UUID 'e4a5b454-f734-5978-94ba-9aff47f28158'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    id_class LowCardinality(String)          -- 'Incremental', 'All zeros', 'Randomized', 'Busy server or unknown class', ...
)
ENGINE = MergeTree
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
