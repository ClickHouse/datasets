-- Related-application paragraphs (continuations, divisionals, priority) as text.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_rel_app_text UUID '828fa34c-1ac8-58a1-958c-a707b2440a81'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    rel_app_text String
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Related-application paragraphs (continuations, divisionals, priority) as text. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
