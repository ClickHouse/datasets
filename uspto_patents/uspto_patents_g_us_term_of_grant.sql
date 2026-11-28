-- Term of grant, terminal disclaimers and term extensions.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_us_term_of_grant UUID 'd32f67a5-661c-544e-b085-78a26a7750b5'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    disclaimer_date Nullable(Date32),
    term_disclaimer String,
    term_grant String,
    term_extension String COMMENT 'Patent term adjustment in days, as text'
)
ENGINE = MergeTree
ORDER BY patent_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Term of grant, terminal disclaimers and term extensions. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
