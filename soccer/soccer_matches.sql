-- The 1,941 matches: the 2017/18 season of the big five European leagues, plus the 2018 World
-- Cup and Euro 2016.
ATTACH TABLE datasets.soccer_matches UUID 'daf04322-515b-56a6-aa4d-73e8b3ea7f82'
(
    match_id UInt32,
    competition LowCardinality(String),
    season_id UInt32,
    round_id UInt32,
    gameweek UInt8,
    date DateTime,
    label String,                               -- 'Arsenal - Leicester City, 4 - 3'
    venue String,
    duration LowCardinality(String),            -- 'Regular', 'ExtraTime', 'Penalties'
    winner_team_id UInt32,                      -- 0 for a draw
    home_team_id UInt32,
    away_team_id UInt32,
    home_score UInt8,
    away_score UInt8
)
ENGINE = MergeTree
ORDER BY (competition, date, match_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
