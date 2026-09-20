-- Did this address answer a ping, and how fast: the ICMP half of the Internet Census 2012, 52 billion
-- probes of the whole IPv4 space between March and December 2012. A row is one probe, not one host,
-- so an address appears as many times as it was pinged - which is not a constant, because the census
-- did not cover the address space evenly.
ATTACH TABLE datasets.census2012_icmp_ping UUID '8dba3e9a-fa23-5a5a-b083-9e95fdf19d99'
(
    ip IPv4 CODEC(Delta(4), ZSTD(6)),        -- the address probed
    time DateTime CODEC(T64, ZSTD(6)),       -- when, rounded to the five minutes the census recorded
    kind Enum8('alive' = 1, 'unreachable' = 2, 'icmp_type' = 3, 'icmp_error' = 4,
               'other' = 5),      -- a result in none of the four documented shapes; the text is in icmp_message
    rtt_us UInt32,                           -- round trip in microseconds, 0 when none was reported
                                             -- (the raw files count in units of 10 us)
    responder IPv4,                          -- who replied, when it was not `ip` itself; 0.0.0.0 otherwise
    icmp_code UInt8,                         -- the number in 'Icmp Type: 11' / 'Icmp Error: 13'
    icmp_message LowCardinality(String)      -- and its text, e.g. 'ICMP Time Exceeded'
)
ENGINE = MergeTree
-- One partition per /8, which is also the shape of the source files: a block is loaded, retried or
-- dropped on its own.
PARTITION BY toUInt8(bitShiftRight(toUInt32(ip), 24))
ORDER BY (ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
