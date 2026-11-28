-- The abstract of each pre-grant publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_published_application_abstract UUID 'a2db848c-4768-5d9e-8ea2-0c0a483e3975'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    application_abstract String
)
ENGINE = MergeTree
ORDER BY pgpub_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The abstract of each pre-grant publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
