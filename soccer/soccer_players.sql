-- The players, as Wyscout had them at the time of the release.
ATTACH TABLE datasets.soccer_players UUID '28e3b6a0-ec38-5cbf-bec0-1b5450582945'
(
    player_id UInt32,
    short_name String,
    first_name String,
    last_name String,
    birth_date String,                          -- as published; empty for a few
    birth_country String,
    passport_country String,
    role_code LowCardinality(String),           -- 'GK', 'DF', 'MD', 'FW'
    role_name LowCardinality(String),
    foot LowCardinality(String),                -- 'left', 'right', 'both', ''
    height UInt16,                              -- cm; 0 where unknown
    weight UInt16,                              -- kg; 0 where unknown
    current_team_id UInt32
)
ENGINE = MergeTree
ORDER BY (player_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
