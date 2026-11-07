-- The loader's ledger: one row a (congress, bill type) zip, written once its bills are in.
--
-- govinfo revises a bill's record whenever anything happens to it, so the current congress
-- is re-fetched on every update and the finished ones are not.
ATTACH TABLE datasets.govinfo_files UUID '0cdddb2e-c961-5b53-8b17-36c737d0709e'
(
    congress UInt16,
    bill_type LowCardinality(String),
    bills UInt32,
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (congress, bill_type)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
