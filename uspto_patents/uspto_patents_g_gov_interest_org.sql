-- Federal agencies named in government interest statements.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_gov_interest_org UUID '1ed5d46c-5186-5f21-8aae-8eb004c54cf4'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    gi_organization_id Nullable(UInt32),
    fedagency_name LowCardinality(String),
    level_one LowCardinality(String),
    level_two LowCardinality(String),
    level_three LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Federal agencies named in government interest statements. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
