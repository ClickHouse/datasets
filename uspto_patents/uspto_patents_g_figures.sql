-- Number of figures and drawing sheets.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_figures UUID '494d253e-6c4e-5d58-a418-e0b2a8afcd44'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    num_figures Nullable(UInt32),
    num_sheets Nullable(UInt32)
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Number of figures and drawing sheets. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
