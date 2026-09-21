-- Reverse DNS at the level of the registries rather than the address: for every delegation in a RIR's
-- database, the in-addr.arpa (or ip6.arpa) zone that covers it and the records found there. Produced
-- by the rir-data.org side of OpenINTEL, hourly.
ATTACH TABLE datasets.openintel_rir_rdns UUID 'b4186957-d982-5650-a315-0590bbd6f6e7'
(
    date Date,                               -- the day of the snapshot file, from its path
    time DateTime,                           -- the snapshot this delegation was seen in
    rir LowCardinality(String),              -- 'RIPE', 'APNIC', 'ARIN', 'AFRINIC', 'LACNIC', 'INTERNIC'
    af UInt8,                                -- 4 or 6
    start_address String,                    -- the delegation's range, as the registry states it
    end_address String,
    prefixes Array(String),                  -- the same range expressed as CIDR prefixes
    host_bit Bool,
    adjusted Bool,                           -- the range was adjusted to fall on prefix boundaries
    rfc_2317 Bool,                           -- a classless in-addr.arpa delegation (RFC 2317)
    rdns_name Array(String),                 -- the reverse zone
    rdns_origin Array(String),               -- and the zone it is delegated from
    rdns_ttl Int64,
    rdns_class LowCardinality(String),
    record_types Array(String),              -- which record types the zone holds: NS, DS, SOA, ...
    records Array(Array(String))             -- and their values, aligned with record_types
)
ENGINE = MergeTree
-- By the file's own day, not by `time`: the records in a snapshot carry a timestamp of their own
-- that does not always fall in the month the file is filed under, and a month has to be one
-- partition for a failed load to be cleanly redone.
-- No PARTITION BY; `date` - the day of the snapshot file, which is not always the month the records
-- inside it claim - leads the sort key instead, because these tables are read as "the registry as it
-- stood on this day".
ORDER BY (date, start_address, time)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
