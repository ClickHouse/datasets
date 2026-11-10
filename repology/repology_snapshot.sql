-- The loader's ledger: one row per table per dump applied, written after the swap.
--
-- Every other table here is a snapshot of Repology's database on one morning, replaced whole
-- by the next day's dump. This table is the only thing that accumulates, and it is how you
-- tell how fresh the rest is and when a reload went wrong - a day on which a table's count
-- fell by a third is visible here and nowhere else.
ATTACH TABLE datasets.repology_snapshot UUID '9862d062-bf84-5501-9134-0a54be6c3aa8'
(
    dump String COMMENT 'The dump file name, which carries the moment Repology generated it',
    generated DateTime('UTC') COMMENT 'Parsed out of that name',
    table String,
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dump, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
