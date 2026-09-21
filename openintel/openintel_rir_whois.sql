-- The RIRs' inetnum/inet6num objects, hourly: who an address range is registered to, when it was
-- created and last changed. The other half of rir-data.org, and the thing you join to when you want
-- to know whose network an address belongs to at a point in the past.
ATTACH TABLE datasets.openintel_rir_whois UUID 'daf43b04-62b6-578c-abf4-3c38d985d05b'
(
    date Date,                               -- the day of the snapshot file, from its path
    time DateTime,                           -- the snapshot this object was seen in
    rir LowCardinality(String),              -- the registry the object came from
    serial Int64,                            -- the registry's own serial for the object
    af UInt8,
    start_address String,
    end_address String,
    prefixes Array(String),
    netname String,
    descr String,
    country LowCardinality(String),          -- as registered, which is not where the addresses are used
    status LowCardinality(String),           -- 'ALLOCATED PA', 'ASSIGNED PI', ...
    maintainer String,                       -- the mnt-by attribute
    created DateTime,
    last_modified DateTime,
    use_route Bool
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
