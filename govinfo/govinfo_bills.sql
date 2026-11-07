-- Every bill and resolution introduced in the United States Congress since 2003: what it was
-- called, who introduced it, what happened to it, and whether it became law.
--
-- From govinfo's BILLSTATUS bulk data, which is the Government Publishing Office's own
-- machine-readable record. Works of the US government; public domain.
--
-- One row a bill. The actions, sponsors, subjects and Congressional Research Service
-- summaries are in the four tables beside this one, joined on `bill_id`.
ATTACH TABLE datasets.govinfo_bills UUID '7610618f-09b1-5f9c-b6d4-f627b4f41369'
(
    bill_id String COMMENT 'congress-type-number, lowercase: 118-hr-1. How a bill is cited everywhere else',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    origin_chamber LowCardinality(String),
    title String COMMENT 'The display title, which is the short title where there is one',
    introduced_date Date32,
    policy_area LowCardinality(String) COMMENT 'The single CRS policy area; the finer subjects are in govinfo_bill_subjects',
    latest_action_date Date32,
    latest_action_text String,
    sponsor_bioguide LowCardinality(String) COMMENT 'Congressional Biographical Directory id, stable across a career',
    sponsor_name String,
    sponsor_party LowCardinality(String),
    sponsor_state LowCardinality(String),
    cosponsor_count UInt16,
    action_count UInt16,
    subject_count UInt16,
    became_law Bool COMMENT 'True where BILLSTATUS records a public or private law number',
    update_date DateTime COMMENT 'When govinfo last revised this record'
)
ENGINE = MergeTree
ORDER BY (congress, bill_type, number)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
