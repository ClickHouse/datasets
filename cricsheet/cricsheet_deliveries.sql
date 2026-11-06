-- One row per ball bowled: 11.7 million of them, from 1,000+ internationals and the major
-- domestic T20 competitions.
--
--     -- The most expensive overs in T20 cricket.
--     SELECT match_id, innings, over, sum(runs_total) AS conceded
--     FROM datasets.cricsheet_deliveries GROUP BY match_id, innings, over
--     ORDER BY conceded DESC LIMIT 10
--
-- A delivery is not always a ball faced: a wide or a no-ball is re-bowled, so `over` and `ball`
-- repeat within an over and `balls_per_over` in cricsheet_matches is the legal count, not the
-- row count. Counting deliveries counts everything that was bowled, which is usually what is
-- wanted; counting legal deliveries means excluding wides and no-balls.
ATTACH TABLE datasets.cricsheet_deliveries UUID '83596f6b-9381-5fed-93a8-eaac0b8445dd'
(
    match_id UInt32,
    innings UInt8,                              -- 1-based; 3 and 4 exist in a Test
    batting_team LowCardinality(String),
    over UInt16,                                -- 0-based, as the source has it
    ball UInt8,                                 -- within the over, 1-based
    batter String,
    bowler String,
    non_striker String,
    runs_batter UInt8,                          -- off the bat
    runs_extras UInt8,
    runs_total UInt8,                           -- the two above, which is what the score moves by
    extra_wides UInt8,
    extra_noballs UInt8,
    extra_byes UInt8,
    extra_legbyes UInt8,
    extra_penalty UInt8,
    -- Empty on the great majority of balls. 'caught', 'bowled', 'lbw', 'run out', 'stumped',
    -- 'caught and bowled', 'hit wicket', 'retired hurt', 'obstructing the field'.
    wicket_kind LowCardinality(String),
    player_out String,
    fielders Array(String)                      -- who took the catch, made the stumping, ran it out
)
ENGINE = MergeTree
ORDER BY (match_id, innings, over, ball)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
