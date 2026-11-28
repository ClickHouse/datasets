-- MTA service alerts since 2012 for subway, bus, LIRR, Metro-North and bridges and tunnels (data.ny.gov 3h5b-5ktz for 2012-2020 and 7kct-peq7 since April 2020).
ATTACH TABLE datasets.mta_service_alerts UUID 'e7b44e7d-420e-53f3-8efe-250c6f3b0b46'
(
    status_id String COMMENT 'Alert id of the 2012-2020 dataset; empty since April 2020',
    alert_id Nullable(UInt32) COMMENT 'Since April 2020',
    event_id Nullable(UInt32) COMMENT 'Since April 2020; the updates of one event share it',
    update_number Nullable(UInt16) COMMENT 'Since April 2020',
    date DateTime('America/New_York'),
    agency LowCardinality(String),
    status_label LowCardinality(String),
    affected String COMMENT 'Lines, routes or facilities affected',
    header String,
    description String
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(date), agency, date)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
