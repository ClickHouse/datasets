-- Every Inside Airbnb snapshot this collection knows of, and where it learned of it.
--
-- The live website lists each area's newest snapshot and the archive of roughly the last twelve
-- months. Older snapshots are still on data.insideairbnb.com but no longer linked; the loader finds
-- them in copies of the website kept by the Internet Archive since 2015 (`source = 'wayback'`,
-- the list committed as inside_airbnb/wayback_snapshots.tsv). Whether a snapshot's files were
-- actually there is in inside_airbnb_files.
--
-- The display names come from the website's own catalogue and are empty for a snapshot known
-- only from an old page, where they were never machine-readable.
ATTACH TABLE datasets.inside_airbnb_snapshots UUID '3709030d-d645-5524-bbb5-5236b483f327'
(
    area LowCardinality(String),
    snapshot_date Date,
    source LowCardinality(String) COMMENT 'site (listed now) or wayback (listed in the past)',
    country_name String,
    region_name String,
    city_name String,
    scrape_id String,
    seen_at DateTime
)
ENGINE = ReplacingMergeTree(seen_at)
ORDER BY (area, snapshot_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
