-- PhenoCam: how many images each camera took each day, as the network itself counts them.
--
-- This is the archive's own inventory, and it is what phenocam_images is checked against: a
-- site-day whose count here is higher than the number of rows there is a day the loader has
-- not finished. Reloaded whole every day.
--
--     -- Days the archive has that the image table does not, yet.
--     SELECT c.site, c.date, c.rgb_count, i.n FROM datasets.phenocam_daily_counts AS c
--     LEFT JOIN (SELECT site, toDate(local_time) AS date, countIf(NOT infrared) AS n
--                FROM datasets.phenocam_images GROUP BY ALL) AS i USING (site, date)
--     WHERE c.rgb_count > i.n LIMIT 10
--
-- The API also returns a few hundred thousand rows of zeros, many of them dated years in the
-- future (a site's calendar is pre-filled); only days on or before the day of loading are kept,
-- zeros included, because a zero on a past day says the camera was down.
ATTACH TABLE datasets.phenocam_daily_counts UUID '9330bf55-a69d-5cd0-a66a-2181c2065ffe'
(
    site LowCardinality(String),
    date Date32 COMMENT 'The site''s local date',
    rgb_count UInt32,
    rgb_meta_count UInt32 COMMENT 'RGB images that have a settings file',
    ir_count UInt32,
    ir_meta_count UInt32
)
ENGINE = MergeTree
ORDER BY (site, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
