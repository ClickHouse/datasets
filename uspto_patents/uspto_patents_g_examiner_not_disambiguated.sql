-- Primary and assistant examiners.
--
-- PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.
ATTACH TABLE datasets.uspto_patents_g_examiner_not_disambiguated UUID 'df60357c-275f-599e-9a8a-058cfa63fc3e'
(
    patent_id String COMMENT 'Patent number as the USPTO prints it: 7654321 for a utility patent, D/PP/RE/H/T prefixes for the other kinds',
    raw_examiner_name_first String,
    raw_examiner_name_last String,
    examiner_role LowCardinality(String) COMMENT 'primary or assistant',
    art_group LowCardinality(String) COMMENT 'Art unit'
)
ENGINE = MergeTree
ORDER BY (patent_id, examiner_role)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Primary and assistant examiners. PatentsView granted patent data (USPTO), CC BY 4.0 - credit PatentsView / USPTO.';
