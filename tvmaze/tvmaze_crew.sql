-- Crew of every show: creators, executive producers, writers, composers and the rest. One row per
-- credit, in TVmaze's order; a person with two roles on a show has two rows.
--
-- Show-level crew only, like tvmaze_cast: per-episode guest crew (the director of one episode) is
-- a request per episode in the API and is not loaded.
ATTACH TABLE datasets.tvmaze_crew UUID 'c9c69257-9f18-53c9-b742-5c600dca7817'
(
    show_id UInt32,
    position UInt16 COMMENT 'Order on TVmaze, from 1',
    type LowCardinality(String) COMMENT 'Creator, Executive Producer, Producer, Developer, Theme Song Composer, ...',
    person_id UInt32 COMMENT 'See tvmaze_people',
    person_name String
)
ENGINE = MergeTree
ORDER BY (show_id, position)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
