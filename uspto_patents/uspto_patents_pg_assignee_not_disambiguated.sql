-- Assignees of published applications as written.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_assignee_not_disambiguated UUID '9a3f2d42-e5f9-544f-ba7d-feb7a0c170e0'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    assignee_sequence UInt32,
    assignee_id String,
    raw_assignee_individual_name_first String,
    raw_assignee_individual_name_last String,
    raw_assignee_organization String,
    assignee_type Nullable(UInt8),
    rawlocation_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, assignee_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignees of published applications as written. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
