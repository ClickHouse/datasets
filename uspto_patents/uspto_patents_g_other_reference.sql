-- Non-patent literature cited by patents: papers, manuals, web pages, as free text.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_other_reference UUID 'e01a36a0-7039-5cdc-af7b-91005d04a7f6'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    other_reference_sequence UInt32,
    other_reference_text String
)
ENGINE = MergeTree
ORDER BY (patent_id, other_reference_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Non-patent literature cited by patents: papers, manuals, web pages, as free text. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
