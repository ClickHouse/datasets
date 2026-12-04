-- Draft schema for a recurring DNS dataset fed by doh_crawler. Not a dataset table yet: it lives in
-- crawler/ so that the tooling, which only reads <dataset>/*.sql, does not create it.
--
-- One row per query, the crawler's JSON line as it is, plus `scan`: the date the weekly scan
-- started, which is what makes two scans comparable. Sorted by (ip, scan) so every scan of one
-- address sits next to each other - a change in reverse DNS is two adjacent rows that differ, and
-- `domain != lagInFrame(domain)` over a window partitioned by ip finds them without a join.
--
-- NXDOMAIN rows are kept, unlike in the 2023 table: "this address lost its name" is half of what a
-- recurring scan is for, and sorted by ip with a constant status they compress to almost nothing.
CREATE TABLE IF NOT EXISTS dns_ptr
(
    scan Date,
    time DateTime64(3, 'UTC'),
    ip IPv4,
    resolver LowCardinality(String),
    -- DNS RCODE; 65535 is not a DNS code but "no answer at all" after every retry, see `error`.
    status UInt16,
    tc Bool, rd Bool, ra Bool, ad Bool, cd Bool,
    -- The answer section as it came, CNAME of an RFC 2317 classless delegation included.
    answers Array(Tuple(name String, type LowCardinality(String), ttl UInt32, data String)),
    -- Extended DNS Errors (RFC 8914): why a SERVFAIL happened, or that an upstream refused.
    ede Array(Tuple(code UInt16, text String)),
    rtt_ms Float32,
    attempts UInt8,
    error String,
    -- The PTR name, as in the 2023 `reversedns.domain`: the first PTR in the answer.
    domain String MATERIALIZED arrayFirst(a -> a.type = 'PTR', answers).data
)
ENGINE = MergeTree
ORDER BY (ip, scan);

-- Forward DNS: one row per (name, type) asked.
CREATE TABLE IF NOT EXISTS dns_forward
(
    scan Date,
    time DateTime64(3, 'UTC'),
    name String,
    type LowCardinality(String),
    resolver LowCardinality(String),
    status UInt16,
    tc Bool, rd Bool, ra Bool, ad Bool, cd Bool,
    answers Array(Tuple(name String, type LowCardinality(String), ttl UInt32, data String)),
    ede Array(Tuple(code UInt16, text String)),
    rtt_ms Float32,
    attempts UInt8,
    error String
)
ENGINE = MergeTree
ORDER BY (name, type, scan);
