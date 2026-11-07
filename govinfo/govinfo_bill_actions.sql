-- Everything that happened to a bill, in order: referral, markup, votes, veto, signature.
--
-- This is where a bill's life is visible. Most bills are referred to a committee and never
-- heard of again, and that is one row; a law has dozens.
ATTACH TABLE datasets.govinfo_bill_actions UUID '162fb203-3c9e-5723-8a8a-dd1df78d884b'
(
    bill_id String COMMENT 'congress-type-number, lowercase: 118-hr-1. How a bill is cited everywhere else',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    seq UInt16 COMMENT 'Position within the bill, in the order BILLSTATUS lists them',
    date Date32,
    text String COMMENT 'The description of the action as the clerk recorded it',
    action_type LowCardinality(String) COMMENT 'IntroReferral, Committee, Floor, President, BecameLaw and others',
    source_system LowCardinality(String) COMMENT 'Which chamber or system recorded it',
    committee String
)
ENGINE = MergeTree
ORDER BY (congress, bill_type, number, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
