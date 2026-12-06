-- Which of Gaia DR4's 498,263 Parquet files are loaded, into which dr4_* table, and what each held.
-- A row lands here only after the insert that carried the file has been checked against the row
-- counts in the files' own footers, so this is both the loader's memory - how a load of 82 TB that
-- runs for days knows where to resume - and the honest answer to "how much of DR4 is here".
--
-- md5 is the one computed after downloading, checked against ESA's _MD5SUM.txt before a row of the
-- file was read. query_id names the insert, which is how gaia/dr4/lib.sh finds and undoes one.
ATTACH TABLE datasets.dr4_files UUID '96c9b00a-f623-52dd-9384-807cc3a155d5'
(
    table LowCardinality(String),   -- 'dr4_gaia_source'
    file String,                    -- relative to the product: 'data/region=000/sector_001/GaiaSource_000_001_001.parquet'
    bytes UInt64,
    rows UInt64,                    -- from the file's Parquet footer, and equal to what the insert wrote
    md5 String,
    query_id String,
    loaded_at DateTime DEFAULT now()
)
-- Replacing, because settling an interrupted run can write a file's row a second time.
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (table, file)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
