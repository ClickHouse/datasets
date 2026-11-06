-- Nearly 20,000 ejections since 1889: who was thrown out, by which umpire, in what inning and
-- for what. Retrosheet compiles these separately from the event files.
--
-- `reason` is free text written by the compiler, so it varies: "Argued Balls and Strikes",
-- "Fighting", "Throwing At Batter". `inning` is -1 where it is not known.
ATTACH TABLE datasets.retrosheet_ejections UUID 'e1fcb5ff-a282-51db-96a7-90c643c5df3c'
(
    game_id String,
    date Date32 COMMENT '1900-01-01 where the compiler did not record one',
    game_number UInt8,
    ejectee_id LowCardinality(String),
    ejectee_name String,
    team LowCardinality(String),
    job LowCardinality(String) COMMENT 'P player, M manager, C coach',
    umpire_id LowCardinality(String),
    umpire_name String,
    inning Int16,
    reason String
)
ENGINE = MergeTree
ORDER BY (date, game_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
