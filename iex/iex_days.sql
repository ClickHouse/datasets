-- The load ledger: one row per trading day, and what the capture for it contained.
--
-- A unit of work is one day's TOPS file. The insert appends, and a failed one undoes its own
-- parts by name, so this ledger is what says whether a day is actually in. The counts come from
-- the parser and from query_log separately - what the capture held against what reached the
-- table - so the monitor has two independent numbers to reconcile.
--
-- `duplicate_segments` is worth watching on its own. IEX retransmits: the same stream offset
-- arrives more than once in a capture, and a parser that took the packets at face value would
-- count those messages twice. The parser deduplicates on the offset and records how many it
-- dropped, so the deduplication is visible rather than assumed.
ATTACH TABLE datasets.iex_days UUID '0b7fbd8a-52c7-5742-b3b8-a485b5236990'
(
    date Date,
    feed LowCardinality(String),                -- 'TOPS'
    version LowCardinality(String),             -- '1.5' or '1.6'
    bytes UInt64,                               -- the gzipped capture as published
    quote_updates UInt64,                       -- counted, not loaded; see the README
    trades UInt64,                              -- from the parser
    trades_loaded UInt64,                       -- from query_log
    events UInt64,
    events_loaded UInt64,
    duplicate_segments UInt64,                  -- retransmitted segments the parser dropped
    loaded_at DateTime DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY (date, feed)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
