-- The loader's ledger: one row per chunk of the archive read, written after the chunk is in.
--
-- The dataset is static - it was published in January 2020 and covers a period that ended in
-- November 2019 - so unlike the rest of this collection there is nothing to refresh and this
-- table does not grow after the first load. It exists because 113.9 GB of NDJSON takes hours
-- to read, and a run that dies should resume at the chunk it reached rather than at the start.
ATTACH TABLE datasets.fourchan_pol_chunks UUID '84f88e35-518a-5603-b0e4-b1d6f14d5b7a'
(
    chunk UInt32,
    bytes UInt64,
    threads UInt32,
    posts UInt32,
    entities UInt32,
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY chunk
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
