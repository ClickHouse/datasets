-- One row per worksheet loaded into usgs_minerals_series: where it came from, its title block,
-- its footnotes, and how many values the parser read from it.
--
-- The footnotes matter: they are where a workbook says that a series changed definition, that a
-- year is an estimate, or who compiled it. They are per sheet, keyed by the superscript digits
-- that the headers carry (and that `usgs_minerals_series.header` keeps).
--
-- It is also the ledger: `rows` is counted by the parser, so the monitor compares it with what
-- the series table holds, and the update compares `bytes`/`etag` with the server's.
ATTACH TABLE datasets.usgs_minerals_files UUID 'b695becf-b28f-5be6-95e8-71598a558b1e'
(
    series LowCardinality(String) COMMENT 'ds140 or ds896',
    file LowCardinality(String) COMMENT 'The workbook, without .xlsx',
    url String COMMENT 'Where it was downloaded from',
    sheet LowCardinality(String),
    commodity LowCardinality(String),
    title String COMMENT 'The title block above the table, joined',
    units_note String COMMENT 'The general unit line of the title block',
    last_modification String COMMENT 'The workbook''s own "Last modification" date, verbatim (ds140 only)',
    footnotes Array(String) COMMENT 'Every non-data line below the table: the symbol legend, the compilers, the numbered notes',
    rows UInt32 COMMENT 'Values the parser read from this sheet',
    bytes UInt64 COMMENT 'Size of the workbook as downloaded',
    etag String COMMENT 'ETag the server sent with the workbook',
    loaded_at DateTime
)
ENGINE = MergeTree
ORDER BY (series, file, sheet)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
