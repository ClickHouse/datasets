-- MTA customer feedback since 2018: one row per complaint, commendation or request, by agency, location, line and category (data.ny.gov nh7m-at3e).
ATTACH TABLE datasets.mta_customer_feedback UUID '3eabd3b6-43c5-565a-a692-67d362396f07'
(
    id String,
    created_at DateTime('America/New_York'),
    agency LowCardinality(String),
    location_category LowCardinality(String),
    location_name LowCardinality(String),
    line_route_branch LowCardinality(String),
    case_type LowCardinality(String) COMMENT 'Complaint, Commendation or Request',
    category LowCardinality(String),
    subcategory LowCardinality(String),
    source_reporting LowCardinality(String),
    status LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (toStartOfMonth(created_at), agency, created_at)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
