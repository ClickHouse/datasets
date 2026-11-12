-- The loader's ledger: one row per n, what was generated and what it was checked against.
ATTACH TABLE datasets.small_graph_files UUID '227211f8-3a8f-58f5-be09-ed1a33cc4331'
(
    n UInt8,
    graphs UInt64,                  -- what geng produced
    expected UInt64,                -- what McKay's table says there should be
    nauty_version String,
    generated_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(generated_at)
ORDER BY n
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
