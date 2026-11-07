-- Contributions from one committee to a candidate: the PAC money, and the party money.
--
-- Same shape as fec_individual_contributions with `cand_id` added, because here the
-- recipient is a candidate rather than only a committee. FEC calls this file pas2.
ATTACH TABLE datasets.fec_committee_contributions UUID '992a6069-fa3c-5e44-b397-12047a8b6431'
(
    cycle UInt16 COMMENT 'The two-year election cycle the filing belongs to, which is also the file it came from',
    cmte_id LowCardinality(String) COMMENT 'The committee that reported it; joins to fec_committees',
    amendment LowCardinality(String) COMMENT 'N new, A amendment, T termination',
    report_type LowCardinality(String) COMMENT 'Which periodic report it was filed on: Q1, M11, 12G, YE',
    primary_general LowCardinality(String) COMMENT 'P primary, G general, R runoff, S special, C convention',
    image_num String COMMENT 'The page of the scanned filing',
    transaction_type LowCardinality(String) COMMENT 'FEC transaction code; 15 is a contribution, 22Y a refund',
    entity_type LowCardinality(String) COMMENT 'IND individual, CCM candidate committee, PAC, ORG, CAN, COM, PTY',
    name String,
    city String,
    state LowCardinality(String),
    zip String,
    employer String,
    occupation String,
    date Date32 COMMENT 'Zero where the filing left it blank or unparseable',
    amount Int64 COMMENT 'Whole dollars. Negative for a refund or a correction',
    other_id LowCardinality(String) COMMENT 'The committee or candidate on the other side, where there is one',
    cand_id LowCardinality(String) COMMENT 'The candidate benefiting; joins to fec_candidates',
    tran_id String,
    file_num UInt64,
    memo_code LowCardinality(String),
    memo_text String,
    sub_id UInt64 COMMENT 'The FEC unique identifier for this row'
)
ENGINE = MergeTree
ORDER BY (cycle, cand_id, date, sub_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
