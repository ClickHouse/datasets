-- Assignees as written on the patent.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_assignee_not_disambiguated UUID '1543dac7-2820-54a8-9eb6-b4c7c6fca16d'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    assignee_sequence UInt32,
    assignee_id String,
    raw_assignee_individual_name_first String,
    raw_assignee_individual_name_last String,
    raw_assignee_organization String,
    assignee_type Nullable(UInt8),
    rawlocation_id String
)
ENGINE = MergeTree
ORDER BY (patent_id, assignee_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignees as written on the patent. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
