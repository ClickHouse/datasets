-- The clubs and national sides.
ATTACH TABLE datasets.soccer_teams UUID 'b52f8595-85d2-5896-a66f-49bcb47ab2db'
(
    team_id UInt32,
    name String,
    official_name String,
    country LowCardinality(String),
    city String,
    type LowCardinality(String)                 -- 'club' or 'national'
)
ENGINE = MergeTree
ORDER BY (team_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
