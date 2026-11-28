-- The description of each drawing of each publication. From one file per publication year.
--
-- PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_pg_draw_desc_text UUID 'd393a123-103e-58c3-be76-e3e5d6c12328'
(
    pgpub_id String COMMENT 'Pre-grant publication number, 11 digits: year and serial (20010000001)',
    draw_desc_sequence UInt32,
    draw_desc_text String,
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY (pgpub_id, draw_desc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The description of each drawing of each publication. From one file per publication year. PatentsView pre-grant publication data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
