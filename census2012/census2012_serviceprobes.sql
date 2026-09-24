-- What answered, and what it said: 180 billion service probes, the largest part of the census by far
-- (5.5 TB of raw log). Each row is one probe of one port of one address with one of Nmap's probe
-- payloads, and `response` is whatever came back.
ATTACH TABLE datasets.census2012_serviceprobes UUID 'fe8467f4-eb0a-5d03-ad81-5f5e94f97c34'
(
    port UInt16,                             -- the port probed
    proto Enum8('tcp' = 1, 'udp' = 2),
    probe LowCardinality(String),            -- the Nmap probe sent: 'GetRequest', 'SSLSessionReq', ...
    ip IPv4 CODEC(Delta(4), ZSTD(6)),
    time DateTime CODEC(T64, ZSTD(6)),
    -- Named rather than enumerated, for the same reason as syncscan: the census's own logs are
    -- spliced here and there, and a value nobody anticipated should cost one row's clarity rather
    -- than a whole file's load. A number that is not 1-5 is kept as itself.
    state LowCardinality(String),            -- 'open', 'open_reset', 'open_timeout', 'closed_reset', 'timeout'
    -- The banner exactly as the census stored it: quoted-printable, because a response is arbitrary
    -- bytes and the logs are tab separated text. `response` decodes it; nothing is stored twice.
    response_qp String,
    response String ALIAS arrayStringConcat(arrayMap(
        (p, i) -> if(i = 1, p, unhex(substring(p, 1, 2)) || substring(p, 3)),
        splitByChar('=', response_qp), arrayEnumerate(splitByChar('=', response_qp))), '')
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages five to ten object operations a second, and partitioning bought nothing here
-- that the sort key does not: the sort key already starts with port, proto and probe
ORDER BY (port, proto, probe, ip, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
