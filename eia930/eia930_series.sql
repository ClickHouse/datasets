-- The 1,537 UTC series EIA publishes in the Form EIA-930 bulk file, one row each.
--
-- This is the provenance table: it says what each series is called, over what period EIA has it,
-- and when they last touched it. The fact table decomposes the series id into columns, so nothing
-- here is needed to query the data - it is here so that a row in eia930 can be traced back to the
-- line it came from, and so that a series which stops reporting is visible as a stale `end`.
ATTACH TABLE datasets.eia930_series UUID 'f289b3c9-181f-55c4-a5d4-66146c4628f9'
(
    series_id String,                           -- EBA.CISO-ALL.NG.SUN.H
    name String,                                -- EIA's own sentence-long description
    units LowCardinality(String),               -- megawatthours, or metric tons of CO2
    ba LowCardinality(String),
    scope LowCardinality(String),                -- ba, region or country; see eia930.sql
    measure LowCardinality(String),
    fuel LowCardinality(String),
    subregion LowCardinality(String),
    counterparty LowCardinality(String),
    period_start DateTime,                      -- as EIA states it, not as we measured it
    period_end DateTime,
    points UInt32,                              -- data points in the file for this series
    last_updated String                         -- EIA's own stamp, in their own format
)
ENGINE = ReplacingMergeTree
ORDER BY series_id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
