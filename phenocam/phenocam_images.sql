-- PhenoCam: every image the network has archived, with the JPEG in the row.
--
-- About 1,170 fixed cameras, most of them in North America, pointed at forests, grassland,
-- crops, tundra and desert, each taking a picture every 15 to 30 minutes since as early as
-- 2000 - 116 million images and about 46 terabytes. The point of the network is phenology,
-- when leaves come out and when they fall, which is why the cameras never move: the same view,
-- every half hour, for up to a quarter of a century.
--
--     -- One camera's year, one image a day at noon.
--     SELECT local_time, bytes FROM datasets.phenocam_images
--     WHERE site = 'harvard' AND NOT infrared AND toHour(local_time) = 12 AND toMinute(local_time) < 30
--       AND toYear(local_time) = 2020
--     ORDER BY local_time LIMIT 1 BY toDate(local_time)
--
-- `local_time` is the wall clock the camera stamped into the file name, in the site's local
-- STANDARD time all year round - PhenoCam never applies daylight saving, so a summer image at
-- 13:29 in Massachusetts was taken at 14:29 by the clock on the wall. It is stored in a
-- DateTime('UTC') only so that no server's time zone shifts it: the digits are the local ones.
-- `time` is the real instant, where the offset is known.
--
-- Infrared images are separate rows with `infrared` true. A camera with an IR-capable sensor
-- takes a second exposure with the IR-cut filter removed, usually seconds after the RGB one and
-- usually - not always - with the same timestamp, so the pairs join on (site, local_time) most
-- of the time and on the nearest RGB image otherwise.
--
-- The JPEG is stored as it was served, CODEC(NONE): a JPEG is already compressed and ZSTD over
-- it gains nothing but CPU. `meta` is the camera's settings file for that exposure, key = value,
-- as the archive serves it next to the image - exposure, white balance, the overlay text,
-- `datetime_original` - and is empty for the images older cameras took without one.
ATTACH TABLE datasets.phenocam_images UUID '199c84b5-d38a-5a3d-baea-d6513e918100'
(
    site LowCardinality(String) COMMENT 'Camera site name; joins phenocam_cameras.site',
    infrared Bool COMMENT 'The near-infrared exposure, rather than the RGB one',
    local_time DateTime('UTC') COMMENT 'Wall clock in the site''s local standard time, from the file name',
    utc_offset Nullable(Int16) COMMENT 'Minutes east of UTC: from the image''s own metadata, else the site''s',
    time Nullable(DateTime('UTC')) ALIAS if(utc_offset IS NULL, NULL, local_time - toIntervalMinute(assumeNotNull(utc_offset))),
    file String COMMENT 'File name in the archive, e.g. harvard_2020_06_01_132907.jpg',
    path String ALIAS concat('/data/archive/', site, '/', formatDateTime(local_time, '%Y/%m/'), file),
    width UInt16 COMMENT 'From the JPEG frame header; 0 if it has none',
    height UInt16,
    bytes UInt32 COMMENT 'Length of the JPEG, so a scan of sizes need not read the images',
    meta Map(String, String) COMMENT 'The camera settings file served beside the image',
    exposure Nullable(Int32) MATERIALIZED toInt32OrNull(meta['exposure']),
    image String CODEC(NONE) COMMENT 'The JPEG, byte for byte'
)
ENGINE = MergeTree
-- No PARTITION BY: the site leads the sort key instead, which is how anyone reads this table.
ORDER BY (site, infrared, local_time, file)
-- Two settings about the size of this table rather than its meaning, the same pair as
-- fourplebs_images. A camera-month arrives as one insert of a few hundred megabytes; left
-- alone ClickHouse would merge those up to 150 GB, rewriting 46 terabytes through object
-- storage several times. Twenty gibibytes is a part big enough to read efficiently and costs
-- about one pass. The part limits have to clear the tens of thousands of inserts the load
-- makes before merges catch up.
SETTINGS disk = 'datasets',
         max_bytes_to_merge_at_max_space_in_pool = 21474836480,
         parts_to_delay_insert = 8000, parts_to_throw_insert = 12000, refresh_parts_interval = 3600;
