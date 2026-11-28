-- Every disambiguated assignee id a patents assignee has had in each PatentsView release, one row per (patent, assignee, release). The source is one column per release; it is unpivoted here.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_persistent_assignee UUID '4cce90f1-a9d6-5d33-9632-3d4a5a31e7b0'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    assignee_sequence UInt32,
    release_date Date COMMENT 'The PatentsView release, from the source column name disamb_assignee_id_<YYYYMMDD>',
    assignee_id String COMMENT 'The disambiguated id in that release; releases without one are omitted'
)
ENGINE = MergeTree
ORDER BY (patent_id, assignee_sequence, release_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Every disambiguated assignee id a patents assignee has had in each PatentsView release, one row per (patent, assignee, release). The source is one column per release; it is unpivoted here. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
