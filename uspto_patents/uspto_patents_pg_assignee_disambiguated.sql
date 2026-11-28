-- Assignees of published applications after disambiguation.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_assignee_disambiguated UUID '867379e7-f734-56b1-abfd-f4a3526337e4'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    assignee_sequence UInt32,
    assignee_id String,
    disambig_assignee_individual_name_first String,
    disambig_assignee_individual_name_last String,
    disambig_assignee_organization String,
    assignee_type Nullable(UInt8) COMMENT 'See uspto_patents_g_assignee_disambiguated',
    location_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, assignee_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignees of published applications after disambiguation. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
