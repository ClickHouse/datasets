-- Who put their name to a bill: the sponsor, and every cosponsor.
--
-- `role` separates the two. A bill has exactly one sponsor and may have hundreds of
-- cosponsors, and `sponsorship_date` is when each one signed on, which is not the date the
-- bill was introduced.
ATTACH TABLE datasets.govinfo_bill_sponsors UUID 'e6fcc679-d9fe-5cdf-892a-e7fc46cb84d5'
(
    bill_id String COMMENT 'congress-type-number, lowercase: 118-hr-1. How a bill is cited everywhere else',
    congress UInt16,
    bill_type LowCardinality(String) COMMENT 'hr, s, hres, sres, hjres, sjres, hconres, sconres',
    number UInt32,
    role LowCardinality(String) COMMENT 'sponsor or cosponsor',
    bioguide_id LowCardinality(String),
    full_name String COMMENT 'As the Congress prints it: Rep. Pelosi, Nancy [D-CA-11]',
    first_name String,
    last_name String,
    party LowCardinality(String),
    state LowCardinality(String),
    sponsorship_date Date32 COMMENT '1900-01-01 for a sponsor, who has no separate date',
    by_request Bool COMMENT 'Introduced at the request of the administration rather than on the own account of the member'
)
ENGINE = MergeTree
ORDER BY (congress, bill_type, number, role, bioguide_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 3600;
