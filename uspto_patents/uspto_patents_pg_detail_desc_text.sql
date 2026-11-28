-- The detailed description section of each publication. From one file per publication year.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_detail_desc_text UUID 'c3369e49-b9ff-5ac7-89e6-6586484c6643'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    description_text String,
    description_length Nullable(UInt32) COMMENT 'Words, as counted by PatentsView',
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The detailed description section of each publication. From one file per publication year. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
