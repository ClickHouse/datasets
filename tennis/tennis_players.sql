-- Who the players are: the biographical side of the ATP database, one row per player. Joins to
-- tennis_matches on winner_id / loser_id.
ATTACH TABLE datasets.tennis_players UUID '9f8de340-6589-536f-a158-c14fe8f620c8'
(
    player_id String,                        -- matches winner_id / loser_id in tennis_matches
    name String,
    atp_name String,                         -- the slug the ATP site uses
    birthdate Date32,                        -- 1970-01-01 where the source has none
    weight UInt16,                           -- kilograms, 0 where unknown
    height UInt16,                           -- centimetres, 0 where unknown
    turned_pro UInt16,                       -- year, 0 where unknown
    birthplace String,
    coaches String,                          -- free text, as the source has it
    hand LowCardinality(String),
    backhand LowCardinality(String),         -- '1' one-handed, '2' two-handed
    ioc LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY player_id
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
