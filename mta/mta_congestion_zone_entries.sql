-- MTA Congestion Relief Zone vehicle entries since the congestion pricing launch on 2025-01-05, per 10 minutes, entry point and vehicle class (data.ny.gov t6yz-b64h).
ATTACH TABLE datasets.mta_congestion_zone_entries UUID '7240fa4a-d5a1-5f6a-854b-d89f4eda1df3'
(
    toll_date Date,
    toll_hour DateTime('America/New_York'),
    toll_10_minute_block DateTime('America/New_York'),
    minute_of_hour UInt8,
    hour_of_day UInt8,
    day_of_week_int UInt8,
    day_of_week LowCardinality(String),
    toll_week Date,
    time_period LowCardinality(String) COMMENT 'Peak or Overnight',
    vehicle_class LowCardinality(String),
    detection_group LowCardinality(String) COMMENT 'Entry point, e.g. Brooklyn Bridge',
    detection_region LowCardinality(String),
    crz_entries UInt32 COMMENT 'Entries into the zone',
    excluded_roadway_entries UInt32 COMMENT 'Entries on the FDR Drive, West Side Highway and other roadways that are not tolled'
)
ENGINE = MergeTree
ORDER BY (toll_date, detection_group, vehicle_class, toll_10_minute_block)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
