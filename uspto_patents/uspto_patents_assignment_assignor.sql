-- Assignors (the conveying party) of recorded assignments.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment_assignor UUID 'dea17694-401d-5fcf-b99c-45d26cae65b4'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    or_name String,
    exec_dt Nullable(Date32) COMMENT 'Execution date',
    ack_dt Nullable(Date32) COMMENT 'Acknowledgement date'
)
ENGINE = MergeTree
ORDER BY rf_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignors (the conveying party) of recorded assignments. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
