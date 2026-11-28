-- Assignees (the receiving party) of recorded assignments.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment_assignee UUID '199ae8fb-8060-5144-80f0-eb0381fe7441'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    ee_name String,
    ee_address_1 String,
    ee_address_2 String,
    ee_city String,
    ee_state String,
    ee_postcode String,
    ee_country String
)
ENGINE = MergeTree
ORDER BY rf_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'Assignees (the receiving party) of recorded assignments. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
