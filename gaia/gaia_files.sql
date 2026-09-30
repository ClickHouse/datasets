-- Which of Gaia DR3's 3,386 source files are in `gaia_source`, and what each one held. A row lands
-- here once that file's stars have been inserted, so this table is both the loader's memory - it is
-- how a load that was deliberately left unfinished knows where to resume - and the honest answer to
-- "how much of Gaia is actually here".
--
-- ESA publishes an md5 for every file. `md5` is the one we computed after downloading, checked
-- against theirs before the rows were read; a file that did not match was never inserted.
ATTACH TABLE datasets.gaia_files UUID '82ff025f-1462-50ca-9365-9315b60a3804'
(
    name String,                      -- 'GaiaSource_000000-003111.csv.gz'
    healpix8_min UInt32,              -- the HEALPix level 8 range this file covers, from its name
    healpix8_max UInt32,
    compressed_bytes UInt64,
    rows UInt64,                      -- what we actually inserted from it
    md5 String,
    loaded_at DateTime
)
-- Replacing, because reloading a file after a failed attempt should leave one row, not two.
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY name
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi';
