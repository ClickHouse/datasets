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
    use_route Bool,

    -- No text index on `descr`, alone among the text columns of the collection, because this
    -- table's parts are too big for one. A text index addresses rows with 32 bits, so
    -- ClickHouse refuses to build one on a part of more than 4,294,967,295 rows:
    --
    --     Code: 344. Cannot materialize text index in part all_1704_2792_4 with 5771007314
    --     rows. Materialization of text index is not supported for parts with more than
    --     4294967295 rows. (SUPPORT_IS_DISABLED)
    --
    -- That part holds 5.77 of the table's 8.88 billion rows and it is not an accident of one
    -- merge: at 39 bytes a row the byte-based merge limits are nowhere near reached, so this
    -- table makes parts of that size as a matter of course and would make more. Declaring the
    -- index anyway would index only the small parts and leave the question of what a merge
    -- does when it produces an oversized part from indexed inputs. Search `descr` with
    -- `ILIKE`, which reads the column, or ask for the whole thing.
)
ENGINE = MergeTree
-- No PARTITION BY; `date` - the day of the snapshot file, which is not always the month the records
-- inside it claim - leads the sort key instead, because these tables are read as "the registry as it
-- stood on this day".
ORDER BY (date, start_address, time)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
