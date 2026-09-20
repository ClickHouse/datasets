-- 68 million traceroutes, run from the census's own nodes towards addresses across the space. The
-- raw result is Nmap-ish text - `hop:address:time,time,time;` - and `hops` pulls the addresses out
-- of it in order, with 0.0.0.0 where a hop did not answer.
ATTACH TABLE datasets.census2012_traceroute UUID 'b0944fff-1db5-564b-89e9-c76c9662bfef'
(
    time DateTime CODEC(T64, ZSTD(6)),
    source IPv4,                             -- the scanning node the trace started from
    target IPv4 CODEC(Delta(4), ZSTD(6)),
    proto Enum8('icmp' = 1, 'udp' = 2),
    result String,                           -- '1:200.164.176.130:20ms,30ms,*;2:...'
    hops Array(IPv4) MATERIALIZED arrayMap(
        h -> toIPv4OrDefault(splitByChar(':', h)[2]),
        arrayFilter(h -> h != '', splitByChar(';', result))),
    hop_count UInt8 MATERIALIZED length(hops)
)
ENGINE = MergeTree
ORDER BY (target, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
