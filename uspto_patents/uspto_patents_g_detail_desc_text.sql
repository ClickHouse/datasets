-- The detailed description section of each granted patent - the bulk of the specification. From one file per grant year.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_detail_desc_text UUID 'fc61e807-49bc-5650-abd2-60b889a65c02'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    description_text String,
    description_length Nullable(UInt32) COMMENT 'Words, as counted by PatentsView - not characters',
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The detailed description section of each granted patent - the bulk of the specification. From one file per grant year. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
