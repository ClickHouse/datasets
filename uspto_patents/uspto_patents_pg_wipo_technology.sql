-- WIPO technology field of each publication.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_wipo_technology UUID '6652e223-751f-54d3-acb6-f5ed38d14327'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    wipo_field_sequence UInt32,
    wipo_field_id Nullable(UInt8),
    wipo_sector_title LowCardinality(String),
    wipo_field_title LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (pgpub_id, wipo_field_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'WIPO technology field of each publication. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
