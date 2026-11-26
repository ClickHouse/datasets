-- MBTA GTFS schedule archive, facilities_properties_definitions.txt: MBTA extension: what each facility property means. Every schedule version since 2009, each record with the service dates it was in effect.
ATTACH TABLE datasets.mbta_gtfs_facilities_properties_definitions UUID '6cd906c2-edbb-5d46-8d50-5dc0d3a6c259'
(
    property_id LowCardinality(String),
    gtfs_active_date Date COMMENT 'First service date the record was in effect: the day after its schedule version was published',
    gtfs_end_date Date COMMENT 'Last service date the record was in effect; earlier than gtfs_active_date when a version was superseded the day it was published',
    definition LowCardinality(String),
    possible_values LowCardinality(String),
    archive_year UInt16 COMMENT 'Year of the LAMP archive file; a record in effect across New Year is split between two years'
)
ENGINE = MergeTree
ORDER BY (property_id, gtfs_active_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
