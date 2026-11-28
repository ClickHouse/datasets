-- MTA monthly ridership and traffic per agency since January 2008 (data.ny.gov xfre-bxip).
ATTACH TABLE datasets.mta_monthly_ridership UUID 'a3ecf7bc-2578-5599-968f-2d6bf25b67d8'
(
    month Date,
    agency LowCardinality(String),
    ridership Float64 COMMENT 'Fractional from 2019: some agencies report estimates'
)
ENGINE = MergeTree
ORDER BY (agency, month)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
