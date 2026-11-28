-- The brief summary section of each publication. From one file per publication year.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_brf_sum_text UUID '7a67e2bf-fa36-523a-838a-bc8babaee80e'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    summary_text String,
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The brief summary section of each publication. From one file per publication year. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
