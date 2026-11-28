-- Government interest statements: federally funded inventions.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_gov_interest UUID '66dc9a0a-94c6-53b7-95e8-c27b0d1f2dc2'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    gi_statement String
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Government interest statements: federally funded inventions. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
