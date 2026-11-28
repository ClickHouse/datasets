-- Every disambiguated inventor id across PatentsView releases, unpivoted: one row per (publication, inventor, release).
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_persistent_inventor UUID '3516359a-7f93-522b-a80c-4d010ee0c272'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    inventor_sequence UInt32,
    release_date Date COMMENT 'From the source column name disamb_inventor_id_<YYYYMMDD>',
    inventor_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, inventor_sequence, release_date)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Every disambiguated inventor id across PatentsView releases, unpivoted: one row per (publication, inventor, release). PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
