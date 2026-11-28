-- The abstract of each granted patent.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_patent_abstract UUID '696f7dd5-ecfa-531f-97de-2820e717cac2'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    patent_abstract String
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The abstract of each granted patent. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
