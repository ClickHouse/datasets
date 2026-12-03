-- Every US amateur radio license the FCC has on file: 1.7 million of them, active and dead.
--
-- One row is one license, which is not quite one person - a licensee may hold several over a
-- lifetime as calls are changed, vanity calls are taken and clubs are formed. `frn` is the FCC
-- Registration Number, an opaque per-licensee id, and it is what links them.
--
--     -- How the license population grew, by operator class.
--     SELECT toYear(grant_date) AS y, operator_class, count() FROM datasets.fcc_amateur_licenses
--     WHERE grant_date IS NOT NULL GROUP BY y, operator_class ORDER BY y
--
-- No names and no street addresses are in this table, and that is a deliberate departure from the
-- source. The FCC's weekly file carries, for all 1.7 million licensees, their full name, their home
-- address, and in the amateur record the name of a club's trustee as well. All of it is public
-- record by statute - it is what every callsign lookup site is built on - but "lawfully public" and
-- "republished in bulk with a SQL interface" are different things, and this collection has answered
-- the same question once before by never loading PeeringDB's table of named contacts.
--
-- What is kept is the geography at a resolution that answers questions about places rather than
-- about people: `state`, `city`, and the first three digits of the ZIP code. A ZIP3 is a region of
-- a hundred thousand people or more. The columns that were dropped are listed in the loader, and
-- the monitor asserts that none of them has crept back in.
--
-- Everything else is as the FCC publishes it, including the parts that look wrong: licenses
-- cancelled before they were granted, expiry dates in 2099, and 52,313 licenses whose operator
-- class is 'P', a code the FCC's own documentation does not define.
ATTACH TABLE datasets.fcc_amateur_licenses UUID '047f8a1c-da2f-502a-a23f-dbb451a38117'
(
    callsign String,
    -- The FCC's internal key for the license, and the join key between its own files. Kept because
    -- it is the only stable identifier a callsign does not provide: callsigns are reissued.
    usi UInt64,
    -- A - active, E - expired, C - cancelled, T - terminated. A callsign may appear several times
    -- with different statuses, which is the history of that callsign being issued and reissued.
    status LowCardinality(String),
    -- HA - the ordinary amateur service, HV - vanity. The vanity programme is why a 1970s callsign
    -- can have a 2015 grant date.
    radio_service LowCardinality(String),
    -- T - Technician, G - General, E - Amateur Extra, A - Advanced, N - Novice, P - undefined in
    -- the FCC's documentation and present on 52,313 licenses. Empty for club and military-recreation
    -- licenses, which have a trustee rather than a class.
    operator_class LowCardinality(String),
    group_code LowCardinality(String),          -- A/B/C/D: the callsign format group
    region_code UInt8,                          -- the call district, 0-10
    -- I - individual, L - limited liability, B - business, etc. This is where a club license is
    -- distinguishable from a person's.
    entity_type LowCardinality(String),
    grant_date Nullable(Date),
    expired_date Nullable(Date),
    cancellation_date Nullable(Date),
    effective_date Nullable(Date),
    last_action_date Nullable(Date),
    -- Geography, truncated. See the note at the top of this file.
    city String,
    state LowCardinality(String),
    zip3 LowCardinality(String),                -- first three digits of the ZIP; '' outside the US
    -- FCC Registration Number: an opaque, stable per-licensee id. Not a name, and the only way to
    -- tell that two callsigns belong to the same holder.
    frn String,
    trustee_callsign String,                    -- for a club license, the callsign of its trustee
    previous_callsign String,                   -- what this callsign was before a vanity change
    previous_operator_class LowCardinality(String),
    -- One file per week, and this is which one. A snapshot is replaced whole, so every row in the
    -- table carries the same value; it is here so that a query can say when it is looking at.
    snapshot_date Date,
    INDEX frn_bf frn TYPE bloom_filter(0.01) GRANULARITY 4
)
ENGINE = MergeTree
-- No PARTITION BY. The table is replaced whole every week and it is 1.7 million rows; a partition
-- would be one more set of objects to create and delete for no gain.
ORDER BY (callsign, usi)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
