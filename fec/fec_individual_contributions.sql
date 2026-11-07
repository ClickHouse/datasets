-- Every itemised contribution from an individual to a federal committee, 1978 onward.
--
-- This is the biggest table in the dataset and the one most people mean by "FEC data": one
-- row a reported contribution, with the donor's name, city, employer and occupation as the
-- committee typed them. They are typed by hand and they are not normalised - the same person
-- appears as several spellings, and the employer field in particular is free text.
--
-- Only itemised contributions are here. A committee reports a contributor by name once their
-- total for the cycle passes $200, so small donors are in the summary totals and not in this
-- table at all. Counting rows is counting itemised gifts, not donors.
ATTACH TABLE datasets.fec_individual_contributions UUID 'd0586dc2-d6d1-5bdf-b604-bed56a0b37ca'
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
