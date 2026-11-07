-- The loader's ledger: one row a bulk file loaded, written after its rows are in.
--
-- The FEC publishes a file per cycle per kind and restates it as amended filings arrive, so a
-- reload replaces that cycle rather than appending to it. This is what records which cycles
-- are present and how many rows each contributed.
ATTACH TABLE datasets.fec_files UUID '21a41876-2839-55e4-b557-6c651bde1ce7'
(
    cycle UInt16,
    kind LowCardinality(String) COMMENT 'cn, cm, ccl, indiv, pas2, oth, oppexp',
    rows_loaded UInt64,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (kind, cycle)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
