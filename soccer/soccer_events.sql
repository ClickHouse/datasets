-- Every on-the-ball event of 1,941 football matches: 3,251,294 passes, duels, shots, fouls and
-- the rest, each with where on the pitch it happened and what the annotator tagged it with.
--
--     -- Where goals are scored from.
--     SELECT start_x, start_y, count() FROM datasets.soccer_events
--     WHERE has(tags, 101) GROUP BY start_x, start_y ORDER BY count() DESC
--
-- The pitch is normalised to 0-100 in both directions, always from the acting team's point of
-- view: x = 0 is that team's own goal line and x = 100 is the opponent's, whichever way they
-- are kicking. So a shot is near x = 100 for both sides, and the raw coordinates cannot be
-- used to tell which half of the ground play was in.
--
-- `tags` is the annotation, and it is where most of the meaning is: 101 is a goal, 1801
-- accurate, 1802 not. soccer_tags has all 58 of them.
ATTACH TABLE datasets.soccer_events UUID '04b6be00-055f-584a-9042-ac42d93b360f'
(
    event_id UInt64,                            -- Wyscout's own, unique across the release
    match_id UInt32,
    competition LowCardinality(String),         -- from the file the event came out of
    team_id UInt32,
    player_id UInt32,                           -- 0 where the event has no player
    period LowCardinality(String),              -- '1H', '2H', 'E1', 'E2' (extra time), 'P' (shootout)
    second Float32,                             -- within the period
    event_name LowCardinality(String),          -- 'Pass', 'Duel', 'Shot', 'Foul', …
    sub_event_name LowCardinality(String),      -- 'Simple pass', 'Air duel', …
    event_code UInt16,
    sub_event_code Int32,                       -- -1 where the source leaves it blank
    -- The pitch is 0-100, but these are Int16 and not UInt8 because exactly one event in the
    -- 3.25 million has x = -1 in the source. It is kept as it was published rather than
    -- clamped to the pitch, so that it reads as the defect it is.
    start_x Int16,
    start_y Int16,
    -- Null where the event has only one position - a touch or a foul, as against a pass or a
    -- carry. Null rather than -1, so that it cannot be confused with a coordinate.
    end_x Nullable(Int16),
    end_y Nullable(Int16),
    tags Array(UInt16)
)
ENGINE = MergeTree
ORDER BY (match_id, period, second, event_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 43200;
