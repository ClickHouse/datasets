-- The subject terms the Congressional Research Service assigned to a bill.
--
-- A controlled vocabulary, unlike `policy_area` which is a single top-level label, so this
-- is the table to use for "what is Congress legislating about".
ATTACH TABLE datasets.govinfo_bill_subjects UUID '2ad2c2ac-e6da-5604-bdcb-946f3275b407'
(
    bill_id String COMMENT 'congress-type-number, lowercase: 118-hr-1. How a bill is cited everywhere else',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    subject LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (congress, bill_type, number, subject)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
