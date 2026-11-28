-- Every disambiguated assignee id across PatentsView releases, unpivoted: one row per (publication, assignee, release).
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_persistent_assignee UUID 'e0b0efe2-d5d0-5732-8cf0-72440d04329e'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    assignee_sequence UInt32,
    release_date Date COMMENT 'From the source column name disamb_assignee_id_<YYYYMMDD>',
    assignee_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, assignee_sequence, release_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Every disambiguated assignee id across PatentsView releases, unpivoted: one row per (publication, assignee, release). PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
