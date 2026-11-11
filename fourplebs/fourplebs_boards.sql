-- The eleven boards, what each one is, and how much of it there is.
--
-- 4plebs archives a specific and deliberate subset of 4chan: the boards where the content has
-- some documentary value and the ones its users asked for. It is not all of 4chan and the
-- selection is not neutral - /pol/ dominates because /pol/ is what people want to study.
ATTACH TABLE datasets.fourplebs_boards UUID 'd0ab2e04-fd6d-54dc-9245-bb377fd21cae'
(
    board LowCardinality(String),
    title String COMMENT 'What 4chan calls the board',
    posts UInt64,
    threads UInt64,
    first DateTime('UTC'),
    last DateTime('UTC'),
    with_file UInt64 COMMENT 'Posts that carried an attachment',
    deleted UInt64 COMMENT 'Posts a moderator removed',
    loaded_at DateTime('UTC') DEFAULT now()
)
ENGINE = ReplacingMergeTree(loaded_at)
ORDER BY board
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
