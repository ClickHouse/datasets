-- One row per archive unit imported, which is how a 38 GB import resumes.
--
-- The ledger behind [spot_prices](../spot_prices/). The historical half arrives as five
-- different file formats spanning a decade, and each unit - a yearly tar, a month of SpotLake, a
-- month of API JSON - is recorded here when it lands.
--
--     SELECT source, min(first_time), max(last_time), sum(rows) FROM datasets.spot_prices_sources
--     GROUP BY source
--
-- It is also the coverage map. The archive has holes - no 2016, no December 2020, Azure and GCP
-- only for the window SpotLake published, and gaps inside months where collection stopped
-- (September 2023 ends on the 18th; October 2023 is missing 629 of its 4,320 snapshots) - and
-- the honest way to see them is to look at what was actually imported rather than to assume the
-- table is continuous. `files` against the data's own distinct timestamps distinguishes a hole
-- the archive really has from one this project introduced.
ATTACH TABLE datasets.spot_prices_sources UUID '73a6fda9-3512-5e82-92ef-f9248b5c229a'
(
    unit String COMMENT 'The unit of work, e.g. ''spotlake/aws/2024-05'' or ''aws-api/tar/2019''',
    cloud LowCardinality(String),
    source LowCardinality(String),
    observation LowCardinality(String),
    -- 'clickhouse-cloud' too: the event feed's gaps copied from the Cloud mirror, one unit per window.
    format LowCardinality(String) COMMENT 'How it was stored: zip-csv-gz, tar-xz, tpxz, json',
    rows UInt64,
    bytes UInt64 COMMENT 'The archive file as it arrived',
    -- How many files the unit contained, for the units that are many files: a SpotLake month is
    -- one CSV per snapshot. It is recorded because a row count cannot tell you whether a
    -- multi-file unit loaded all of itself - see the import guard in lib.sh - and because it
    -- lets the monitor re-check that afterwards: uniqExact(time) over the month must still
    -- equal this. 0 for the units that are a single file.
    files UInt32,
    first_time DateTime,
    last_time DateTime,
    loaded_at DateTime
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY unit
SETTINGS disk = 'datasets', refresh_parts_interval = 60;
