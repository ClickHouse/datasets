-- Inventors of published applications as written.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_inventor_not_disambiguated UUID 'c837ec09-9d39-5c4e-b889-b2b9b7daec47'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    inventor_sequence UInt32,
    inventor_id String,
    raw_inventor_name_first String,
    raw_inventor_name_last String,
    deceased_flag Nullable(Bool),
    rawlocation_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, inventor_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Inventors of published applications as written. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
