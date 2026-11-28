-- Assignees (owners at issue) after PatentsView disambiguation: one assignee_id per real-world organisation or person.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_assignee_disambiguated UUID '575d148f-7c4b-594c-9fc6-74f1776eb69f'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    assignee_sequence UInt32,
    assignee_id String COMMENT 'Disambiguated assignee; stable only within a release, see g_persistent_assignee',
    disambig_assignee_individual_name_first String,
    disambig_assignee_individual_name_last String,
    disambig_assignee_organization String,
    assignee_type Nullable(UInt8) COMMENT '2 US company, 3 foreign company, 4 US individual, 5 foreign individual, 6 US government, 7 foreign government, 8 county government, 9 state government; 1x is part-interest',
    location_id String COMMENT 'Joins uspto_patents_g_location_disambiguated'
)
ENGINE = MergeTree
ORDER BY (patent_id, assignee_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignees (owners at issue) after PatentsView disambiguation: one assignee_id per real-world organisation or person. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
