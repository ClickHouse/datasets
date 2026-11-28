-- Which application, publication and granted patent belong together.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_granted_pgpubs_crosswalk UUID '2215af9c-4b0d-5474-9fdb-d68280455169'
(
    pgpub_id String COMMENT 'Empty for an application that was granted without being published',
    application_id String,
    patent_id String COMMENT 'Empty for a publication that has not been granted',
    current_pgpub_id_flag Nullable(Bool) COMMENT 'The latest publication of the application',
    current_patent_id_flag Nullable(Bool) COMMENT 'The latest patent of the application'
)
ENGINE = MergeTree
ORDER BY (application_id, pgpub_id, patent_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Which application, publication and granted patent belong together. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
