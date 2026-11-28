-- The description of each drawing, one row per figure paragraph. From one file per grant year.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_draw_desc_text UUID '73a3fdc8-3886-51ce-a028-a930987983bb'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    draw_desc_sequence UInt32,
    draw_desc_text String,
    file_year UInt16 COMMENT 'The year in the name of the source file this row came from'
)
ENGINE = MergeTree
ORDER BY (patent_id, draw_desc_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The description of each drawing, one row per figure paragraph. From one file per grant year. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
