-- One row per completed reload of earthchem_analyses and earthchem_values.
--
-- `source_count` is the API's own `count` at the start of the load, and it is an estimate: it
-- moves by a few percent with nothing else changing (752,534 with a page size given and 772,804
-- without one, a minute apart on 2026-11-29). `analyses` and `value_rows` are what the crawl read,
-- shard by shard, and what was swapped in; the monitor reconciles them with the tables.
ATTACH TABLE datasets.earthchem_loads UUID '15fecae0-122d-5abe-ad95-5a55817f66ad'
(
    loaded_at DateTime COMMENT 'when the swap was made',
    source_count UInt32 COMMENT 'the API''s count of analyses (approximate)',
    analyses UInt32 COMMENT 'rows swapped into earthchem_analyses',
    value_rows UInt32 COMMENT 'rows swapped into earthchem_values',
    shards UInt16,
    requests UInt32
)
ENGINE = MergeTree
ORDER BY loaded_at
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
