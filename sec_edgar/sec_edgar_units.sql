-- The load ledger of the quarterly data sets: one row per table per zip.
--
-- A unit of work is one zip of the insider (Forms 3/4/5), 13F or Form D data sets, and all of its
-- tables load or none do. Each row has the source's own count - the lines of that file, header
-- excluded - and what query_log says the insert wrote; the loader refuses to record a unit unless
-- the two are equal, and the monitor checks every table's count against the sum of its rows here.
--
-- SEC EDGAR, public domain (work of the US government).
ATTACH TABLE datasets.sec_edgar_units UUID '482cd673-c448-5c7d-894a-d98f0067c3fd'
(
    family LowCardinality(String) COMMENT 'insider, 13f or formd',
    unit String COMMENT 'The zip, less its family suffix: 2026q1, 01jun2026-31aug2026',
    table LowCardinality(String) COMMENT 'The table these rows went into',
    file String COMMENT 'The file in the zip they came from',
    source_rows UInt64 COMMENT 'Lines in that file, header excluded',
    loaded_rows UInt64 COMMENT 'Rows the insert wrote, from query_log',
    zip_bytes UInt64,
    url String,
    loaded_at DateTime DEFAULT now()
)
ENGINE = MergeTree
ORDER BY (family, unit, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
