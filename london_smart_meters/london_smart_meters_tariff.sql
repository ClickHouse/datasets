-- The dynamic tariff signal: which price band was in force in each half hour of 2013.
--
-- The ToU arm of the experiment saw one of three bands - Low, Normal or High - announced a day
-- ahead. This is that schedule, and it is what makes the dataset an experiment rather than a
-- recording: join it to london_smart_meters and the question "do households actually move load
-- when you charge them more" becomes a GROUP BY.
--
--     SELECT t.level, round(avg(m.kwh), 4) AS mean_kwh
--     FROM datasets.london_smart_meters m
--     INNER JOIN datasets.london_smart_meters_tariff t ON t.time = m.time
--     WHERE m.tariff = 'ToU' AND m.kwh IS NOT NULL
--     GROUP BY t.level
--
-- THE PRICES ARE NOT IN THE FILE. The source publishes the band and not the pence per kilowatt
-- hour that went with it, so neither does this table. The project's own reports give the three
-- price points; they are not repeated here, because a number this table asserts should be a
-- number this table was given.
ATTACH TABLE datasets.london_smart_meters_tariff UUID 'be063490-2db9-5df9-8e7d-3dfb903ce95c'
(
    time DateTime,                              -- the half hour, London local time
    level LowCardinality(String)                -- 'Low', 'Normal' or 'High'
)
ENGINE = MergeTree
PARTITION BY tuple()
ORDER BY time
SETTINGS disk = 'london_smart_meters', refresh_parts_interval = 86400;
