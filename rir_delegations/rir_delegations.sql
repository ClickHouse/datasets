-- Who holds every IPv4 block, IPv6 block and AS number on the internet, every day since 2003.
--
-- The five Regional Internet Registries each publish one file a day in the RIR Statistics Exchange
-- Format: a complete list of the resources they have delegated, with the country of the holder, the
-- date of the delegation and its status. This table is every one of those files, kept as published.
--
-- A row is therefore a *snapshot*, not an event: the same /19 appears once per day for as long as
-- it stays delegated. That is what makes the history answerable - when a block changed country,
-- when a transfer moved it between registries, when an allocation first appeared or disappeared -
-- and the sort key is built for exactly that, putting every day of one resource next to each other:
--
--     SELECT snapshot_date, registry, country, status FROM datasets.rir_delegations
--     WHERE resource_type = 'ipv4' AND start_ip = toIPv6('::ffff:2.56.248.0') ORDER BY snapshot_date
--
-- Collapsing the snapshots into validity intervals is one query away, and is usually what you want
-- before joining this to anything:
--
--     SELECT registry, country, status, min(snapshot_date) AS from, max(snapshot_date) AS to
--     FROM datasets.rir_delegations WHERE resource_type = 'asn' AND start_asn = 13335
--     GROUP BY registry, country, status, opaque_id ORDER BY from
--
-- 'value' means three different things, as the format defines it: for ipv4 the number of addresses
-- (not a prefix length, and not necessarily a power of two - an old ARIN block may be any count);
-- for ipv6 the prefix length; for asn the number of consecutive AS numbers. prefix_length is
-- derived where it is meaningful and 0 where it is not.
--
-- start_ip and start_asn are sentinels rather than nulls: an asn row has start_ip = '::' and an
-- address row has start_asn = 0. A nullable sort key costs a byte and a branch per row on eleven
-- billion rows to express something the resource_type column already says.
--
-- country is the country of the *organisation the registry billed*, which is not where the
-- addresses are used and never was. It is a registration fact. Geolocation it is not.
ATTACH TABLE datasets.rir_delegations UUID '7955c400-85a6-52cc-a241-84f35f4ff79b'
(
    resource_type LowCardinality(String),       -- 'ipv4', 'ipv6' or 'asn'
    start_ip IPv6,                              -- first address; '::' for asn rows
    start_asn UInt32,                           -- first AS number; 0 for address rows
    snapshot_date Date,                         -- the day's file this row came from
    registry LowCardinality(String),            -- afrinic, apnic, arin, lacnic, ripencc
    country LowCardinality(String),             -- ISO-3166 alpha-2 of the holder, '' if none
    value UInt64,                               -- ipv4: addresses; ipv6: prefix length; asn: count
    prefix_length UInt8,                        -- derived; 0 where the block is not CIDR-aligned
    delegated Nullable(Date),                   -- date of the delegation; NULL if unparseable
    status LowCardinality(String),              -- allocated, assigned, available, reserved
    opaque_id String,                           -- stable id of the holder; '' before 2008-02-14
    extensions String                           -- anything after opaque-id; usually empty
)
ENGINE = MergeTree
ORDER BY (resource_type, start_ip, start_asn, snapshot_date, registry)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
