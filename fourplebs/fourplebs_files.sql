-- The loader's ledger: one row per board file of one dump, written after the board is in.
--
-- 4plebs publishes a new dump roughly once a year - 2024-01, then 2026-01 - and each is the
-- whole archive again rather than an increment, so a new dump replaces everything. The ledger
-- records which dump each board came from, which is how a resumed run knows what it has.
ATTACH TABLE datasets.fourplebs_files UUID 'a3330ee6-0965-5070-b67e-eee4eea8186a'
(
    dump String COMMENT 'The archive.org item, e.g. 4plebs-org-data-dump-2026-01',
    board LowCardinality(String),
    file String,
    bytes UInt64 COMMENT 'Compressed size of the board file',
    posts UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dump, board)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
