-- The loader's ledger: one row per table per dump applied, written after the swap.
--
-- Every other table here is a snapshot of Wikidata on one morning, replaced whole by the next
-- dump. This is the only thing that accumulates, and it is how to tell how fresh the rest is and
-- to see a reload that went wrong.
ATTACH TABLE datasets.wikidata_dumps UUID '711e7d13-412c-5416-b856-ccc00f95a78c'
(
    dump String COMMENT 'The dump date, from the file name: wikidata-20261106-all.json.bz2',
    generated Date COMMENT 'Parsed out of that name',
    table String,
    rows UInt64,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (dump, table)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
