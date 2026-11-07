-- Transfers between committees: party committees funding their own, joint fundraising
-- committees distributing, and the rest of the money that moves without a donor.
--
-- FEC calls this file oth. The columns are those of fec_individual_contributions, because the
-- filing form is the same one.
ATTACH TABLE datasets.fec_committee_transfers UUID 'bd3dd8bb-c8a6-5440-950f-dc32663ebb77'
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
    tran_id String,
    file_num UInt64,
    memo_code LowCardinality(String),
    memo_text String,
    sub_id UInt64 COMMENT 'The FEC unique identifier for this row'
)
ENGINE = MergeTree
ORDER BY (cycle, cmte_id, date, sub_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
