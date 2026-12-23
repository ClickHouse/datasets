-- The b-file ledger summed up by thousand: one row per directory of the export's file tree.
--
-- `terms` is what the parser counted in the files and `terms_loaded` what the table holds: two
-- independent counts of the same thing. `oeis_bfiles_files` has the detail, one row per b-file.
-- A310 to A315 are missing because no sequence there has a b-file. Read it with FINAL.
ATTACH TABLE datasets.oeis_bfiles_loaded UUID '046fbab6-ed5e-54ce-b18e-d330849cbc5d'
(
    prefix LowCardinality(String),              -- 'A000', 'A001', … the export's directory name
    files UInt32,                               -- b-files in that directory
    terms UInt64,                               -- from the parser
    terms_loaded UInt64,                        -- from the table
    too_big_for_int256 UInt64,
    bytes UInt64,                               -- size of the files
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY prefix
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
