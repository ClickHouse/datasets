-- The loader's ledger: one row per source file, with what it produced.
--
-- PubChem rebuilds these files nightly, so every table here is a snapshot of one night. This
-- says which night, and is what the loader compares against to decide whether to download a
-- file again.
ATTACH TABLE datasets.pubchem_files UUID 'aed588a3-d14b-51d2-adb8-6a3ee1708881'
(
    file String,                                -- 'Compound/Extras/CID-SMILES.gz'
    target LowCardinality(String),              -- the table it fed
    bytes UInt64,
    modified DateTime('UTC'),                   -- from the FTP listing
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY file
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
