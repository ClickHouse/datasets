-- The b-file ledger: one row per b-file, with the version of it that is in `oeis_bfiles`.
--
-- The OEIS git export holds no b-files, only Git LFS pointers to them, and a pointer carries the
-- SHA-256 of the file. Comparing the pointers with this table says exactly which b-files are new,
-- changed or withdrawn, without asking oeis.org anything - see oeis/bfiles/run.sh.
--
-- A withdrawn b-file keeps a row with an empty `oid` and no terms. Read it with FINAL.
ATTACH TABLE datasets.oeis_bfiles_files UUID 'b477680c-f000-5788-9edc-0ab2a3d19565'
(
    a_number UInt32,                            -- 40 is A000040
    oid String,                                 -- SHA-256 from the export's pointer; '' if withdrawn
    bytes UInt64,                               -- size of the file; the first crawl's rows have the pointer's
    terms UInt64,                               -- terms parsed from the file
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY a_number
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
