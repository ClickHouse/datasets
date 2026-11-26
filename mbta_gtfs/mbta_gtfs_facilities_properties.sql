-- MBTA GTFS schedule archive, facilities_properties.txt: MBTA extension: property values of each facility. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_facilities_properties UUID '4e2c3c92-feae-5f7d-b62a-801de4582b7e'
(
    facility_id LowCardinality(String),
    property_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    value LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (facility_id, property_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
