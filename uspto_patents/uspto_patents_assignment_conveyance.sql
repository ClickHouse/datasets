-- The Office of the Chief Economists classification of each conveyance.
--
-- USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).
ATTACH TABLE datasets.uspto_patents_assignment_conveyance UUID '6824041d-51dd-5a58-8005-fd18f86a8da5'
(
    rf_id UInt64 COMMENT 'Reel and frame of the recorded document, reel_no * 10000 + frame_no; joins the assignment tables',
    convey_ty LowCardinality(String) COMMENT 'assignment, employer assignment, security, release, merger, namechg, license, govern, correct, missing, other',
    employer_assign Nullable(Bool) COMMENT 'An assignment from employee inventors to their employer'
)
ENGINE = MergeTree
ORDER BY rf_id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400
COMMENT 'The Office of the Chief Economists classification of each conveyance. USPTO Patent Assignment Dataset (Office of the Chief Economist), public domain (US Government work).';
