-- The brief summary section of each granted patent. From one file per grant year.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_brf_sum_text UUID '06266f6b-146e-573b-a5bf-f5db520ef853'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    summary_text String,
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The brief summary section of each granted patent. From one file per grant year. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
