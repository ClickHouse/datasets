-- The eighteen source files of GML's Trends product, and the loader's ledger.
--
--     SELECT file, created, rows, loaded_at FROM datasets.noaa_gml_files ORDER BY file
--
-- `created` is the "File Creation" line inside each file, which is when GML last regenerated
-- it. The global monthly and annual files are regenerated about monthly, the Mauna Loa daily
-- and weekly ones and the global daily curve every day.
ATTACH TABLE datasets.noaa_gml_files UUID 'd8bbe54a-df82-5c86-8d3f-4053b919c4c7'
(
    file LowCardinality(String),                -- 'co2/co2_mm_gl.txt'
    tbl LowCardinality(String),                 -- the table it went into
    created DateTime('UTC'),                    -- from the file's header
    rows UInt32,                                -- data lines in the file
    bytes UInt32,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = MergeTree
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
