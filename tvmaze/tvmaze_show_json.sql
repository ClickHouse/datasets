-- Every show in TVmaze as its API serves it: one row per show, the show with its cast, crew,
-- alternate titles and seasons embedded, and its complete episode list - specials included - as a
-- second document.
--
-- This is the source of truth for every other tvmaze_ table, and the loader's ledger as well: a
-- show is loaded when its row here carries the `updated` timestamp TVmaze's update index gives
-- for it, and every normalised table is rebuilt from this one on each run.
--
-- Query it with FINAL. A show that changes is fetched again and inserted again, and a show that
-- TVmaze deletes gets a tombstone row (deleted = 1); FINAL keeps the newest row per show and hides
-- the tombstones. Without FINAL you see every version that has not been merged away yet.
--
--     SELECT JSONExtractString(show, 'name') FROM datasets.tvmaze_show_json FINAL WHERE id = 1
ATTACH TABLE datasets.tvmaze_show_json UUID '20c91648-50a4-5a81-b6b0-09f44c5a6c25'
(
    id UInt32 COMMENT 'TVmaze show id: https://www.tvmaze.com/shows/<id>',
    updated DateTime('UTC') COMMENT 'The show''s own `updated` field: when anything about it, its episodes included, last changed on TVmaze. On a tombstone, the index''s timestamp, or zero for a show that left the index',
    fetched_at DateTime('UTC') COMMENT 'When the loader fetched it; the version ReplacingMergeTree keeps the newest of',
    deleted UInt8 COMMENT '1 on a tombstone: the show answered 404, was merged into another id, or left the update index',
    show String COMMENT 'GET /shows/<id>?embed[]=cast&embed[]=crew&embed[]=akas&embed[]=seasons, as served',
    episodes String COMMENT 'GET /shows/<id>/episodes?specials=1, as served: a JSON array, regular episodes and specials in airing order'
)
ENGINE = ReplacingMergeTree(fetched_at, deleted)
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
