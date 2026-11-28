-- Document identifiers the USPTO could not match as filed, with the administrative match it found.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment_documentid_admin UUID '4ae0f82b-bb8d-555e-ae21-451e5af769d6'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    appno_doc_num String,
    grant_doc_num String,
    admin_appl_id_for_grant String,
    admin_pat_no_for_appno String,
    error LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (rf_id, grant_doc_num, appno_doc_num)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Document identifiers the USPTO could not match as filed, with the administrative match it found. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
