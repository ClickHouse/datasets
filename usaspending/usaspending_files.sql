-- The load ledger: one row per fiscal year per kind of each archive generation, as it moves from
-- staged to live.
--
-- USAspending regenerates its whole award data archive about once a month - one zip per fiscal
-- year per award type, every file carrying the generation date in its name - and the loader
-- rebuilds both tables from a generation through a build table, a fiscal year at a time, and
-- swaps each table in whole when every year of the generation is in. A row is written `staged`
-- when a year's rows have reached the build table, and again as `live` after the swap.
--
-- `api_count` is USAspending's own count of transactions for that fiscal year and award type,
-- asked of its API when the year was loaded (for FY2001-2006, the row count the custom download
-- reported). The archive is a snapshot and the API is live, so the two differ by the edits of the
-- days between them - 99 of 4,505,872 for FY2008 contracts, 1,218 of 25,183,480 for FY2020
-- assistance on 2026-11-28 - and the monitor allows half a per cent for closed years.
ATTACH TABLE datasets.usaspending_files UUID '394e713f-2232-5687-a065-0f4881a5d9df'
(
    generation Date COMMENT 'The archive generation, from the file names (FY2008_All_Contracts_Full_20261106.zip)',
    kind LowCardinality(String) COMMENT 'contracts or assistance',
    fiscal_year UInt16,
    file String COMMENT 'The zip; for FY2001-2006 the cached custom download',
    zip_bytes UInt64,
    csv_files UInt16 COMMENT 'CSV members in the zip, a million rows each but the last',
    rows UInt64 COMMENT 'Rows inserted, from query_log',
    api_count Nullable(UInt64) COMMENT 'USAspending''s own transaction count for the fiscal year and kind, where it gives one',
    status LowCardinality(String) COMMENT 'staged, then live after the swap',
    updated_at DateTime
)
ENGINE = ReplacingMergeTree(updated_at)
ORDER BY (generation, kind, fiscal_year)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
