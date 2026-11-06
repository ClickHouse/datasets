-- Every ballpark a covered game was played in: 672 of them, from Inlet Park in Atlantic City
-- to the current stadiums, with the dates each was in use.
--
-- `park_id` in retrosheet_games points here.
ATTACH TABLE datasets.retrosheet_parks UUID '5a2338a3-964f-51b8-99d5-71b9097f0e78'
(
    park_id LowCardinality(String),
    name String,
    aka String COMMENT 'Other names the park went by',
    city String,
    state LowCardinality(String),
    first_game Nullable(Date32),
    last_game Nullable(Date32),
    league LowCardinality(String),
    notes String
)
ENGINE = MergeTree
ORDER BY park_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
