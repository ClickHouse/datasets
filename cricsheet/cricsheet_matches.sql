-- One row per match: who played, where, what the toss did and who won.
--
-- Cricsheet is a volunteer project that has been transcribing scorecards into structured ball-by-ball
-- data since 2009, and it is the only complete open archive of its kind for any sport.
ATTACH TABLE datasets.cricsheet_matches UUID 'a2661e81-05c7-5e1a-bb0a-3f194afa7b1c'
(
    match_id UInt32,                            -- cricsheet's own file number
    -- 'T20', 'ODI', 'Test', 'IT20' (international T20), 'ODM' and 'MDM' (the women's
    -- one-day and multi-day domestic competitions).
    match_type LowCardinality(String),
    gender LowCardinality(String),              -- 'male' or 'female'
    team_type LowCardinality(String),           -- 'international', 'club', 'franchise'
    -- The first day of play. A Test runs over several, which is what `dates` is for.
    date Date,
    dates Array(Date),
    season String,                              -- '2024' or '2023/24' - the source's own form
    teams Array(String),
    venue String,
    city String,
    event_name String,                          -- the competition, where the source names one
    match_number Int32,                         -- within the event; -1 when it is not numbered
    balls_per_over UInt8,                       -- 6, except for the handful of 8-ball-over matches
    overs_limit Int32,                          -- the limit per innings; -1 in a Test
    toss_winner String,
    toss_decision LowCardinality(String),       -- 'bat' or 'field'
    -- The result. `winner` is empty for a tie, a draw or a no-result, and `result` says which.
    winner String,
    result LowCardinality(String),              -- '', 'tie', 'draw', 'no result'
    won_by_runs Int32,                          -- -1 when it was not won by runs
    won_by_wickets Int32,                       -- -1 when it was not won by wickets
    win_method LowCardinality(String),          -- 'D/L', 'VJD', '' - rain-rule adjustments
    player_of_match Array(String),
    umpires Array(String)
)
ENGINE = MergeTree
ORDER BY (match_type, date, match_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
