-- Federal agencies named in government interest statements.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_gov_interest_org UUID '5e342671-d41e-5dcd-9ffa-de799164bb59'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    gi_organization_id Nullable(UInt32),
    fedagency_name LowCardinality(String),
    level_one LowCardinality(String),
    level_two LowCardinality(String),
    level_three LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Federal agencies named in government interest statements. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
