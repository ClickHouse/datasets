-- Inventors of published applications after disambiguation; the inventor ids are shared with the granted tables.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_inventor_disambiguated UUID '044a0bde-d45c-58c8-aefd-3955aed76d88'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    inventor_sequence UInt32,
    inventor_id String,
    disambig_inventor_name_first String,
    disambig_inventor_name_last String,
    gender_code LowCardinality(String) COMMENT 'M, F, U or empty: name-based attribution',
    location_id String
)
ENGINE = MergeTree
ORDER BY (pgpub_id, inventor_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Inventors of published applications after disambiguation; the inventor ids are shared with the granted tables. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
