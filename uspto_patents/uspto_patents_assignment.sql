-- Every assignment (ownership transfer, security interest, name change ...) recorded at the USPTO since 1970: one row per recorded document.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment UUID '2ebb673b-2bc3-5589-8753-16c00440609b'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    file_id UInt8 COMMENT 'Which source file of the dataset the row came from',
    cname String COMMENT 'Correspondent name',
    caddress_1 String,
    caddress_2 String,
    caddress_3 String,
    caddress_4 String,
    reel_no UInt32,
    frame_no UInt32,
    convey_text String COMMENT 'The conveyance as recorded: ASSIGNMENT OF ASSIGNORS INTEREST, SECURITY INTEREST, MERGER ...',
    record_dt Nullable(Date32) COMMENT 'Date recorded at the USPTO',
    last_update_dt Nullable(Date32),
    page_count Nullable(UInt32),
    purge_in LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY rf_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Every assignment (ownership transfer, security interest, name change ...) recorded at the USPTO since 1970: one row per recorded document. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
