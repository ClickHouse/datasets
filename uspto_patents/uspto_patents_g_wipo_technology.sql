-- WIPO technology field (35 fields in 5 sectors) derived from IPC.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_wipo_technology UUID 'aaa52414-e149-56a0-bd13-6bf5ad5866f9'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    wipo_field_sequence UInt32,
    wipo_field_id Nullable(UInt8),
    wipo_sector_title LowCardinality(String),
    wipo_field_title LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (patent_id, wipo_field_sequence)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'WIPO technology field (35 fields in 5 sectors) derived from IPC. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
