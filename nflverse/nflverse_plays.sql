-- Every play of every NFL game since 1999: 1.2 million of them, with the context a play
-- happened in and the two numbers that made nflfastR famous.
--
--     -- Fourth down, and whether going for it pays.
--     SELECT play_type, count(), round(avg(epa), 3) AS avg_epa
--     FROM datasets.nflverse_plays WHERE down = 4 GROUP BY play_type ORDER BY count() DESC
--
-- epa is expected points added: the change in the drive's expected points, so a positive number
-- is a play that helped. wp is the win probability before the snap. Both are nflverse's own
-- model output rather than anything the league publishes, and both are null on the plays where
-- the model does not apply - timeouts, the end of a quarter, a penalty with no snap.
--
-- Forty columns of the source's 372. The rest is the model's inputs and intermediate terms,
-- half a dozen spellings of every player id, and a column per probability it emits; these are
-- the play, the situation it happened in, and what came of it.
ATTACH TABLE datasets.nflverse_plays UUID 'dff9bee3-8095-5b83-8bfe-298a9233089d'
(
    season UInt16,
    play_id UInt32,
    game_id String,
    home_team LowCardinality(String),
    away_team LowCardinality(String),
    season_type LowCardinality(String),
    week UInt8,
    posteam LowCardinality(String),
    defteam LowCardinality(String),
    yardline_100 Nullable(UInt8),
    game_seconds_remaining Nullable(UInt16),
    drive Nullable(UInt8),
    qtr UInt8,
    down Nullable(UInt8),
    clock String,
    ydstogo Nullable(UInt8),
    play_type LowCardinality(String),
    yards_gained Nullable(Int16),
    play_desc String,
    pass_length LowCardinality(String),
    air_yards Nullable(Int16),
    field_goal_result LowCardinality(String),
    kick_distance Nullable(UInt8),
    extra_point_result LowCardinality(String),
    total_home_score UInt8,
    total_away_score UInt8,
    score_differential Nullable(Int16),
    epa Nullable(Float32),
    wp Nullable(Float32),
    interception Nullable(UInt8),
    penalty Nullable(UInt8),
    sack Nullable(UInt8),
    touchdown Nullable(UInt8),
    two_point_attempt Nullable(UInt8),
    fumble Nullable(UInt8),
    complete_pass Nullable(UInt8),
    passer_player_name String,
    receiver_player_name String,
    rusher_player_name String,
    series_result LowCardinality(String)
)ENGINE = MergeTree
-- Season first: almost every question is about one year or a range of them.
ORDER BY (season, game_id, play_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
