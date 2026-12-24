-- Publicly disclosed HackerOne bug bounty reports: one row per report, from data.csv of
-- github.com/reddelexc/hackerone-reports. first_seen comes from the git history of that file.
ATTACH TABLE datasets.hackerone_reports UUID '2b9ad529-dd7d-576e-9e5d-86aa5a224a09'
(
    id UInt32 COMMENT 'HackerOne report number, assigned in order of submission',
    first_seen Date COMMENT 'Date of the first commit of data.csv that lists the report: disclosed on or before it. 2019-04-19 is the first commit, with everything disclosed until then',
    program LowCardinality(String) COMMENT 'The program that received the report, by its display name',
    title String,
    weakness LowCardinality(String) COMMENT 'HackerOne weakness type, mostly CWE names. Empty where the report has none',
    upvotes UInt32 COMMENT 'As of the last time the source refreshed the report',
    bounty Decimal(10, 2) COMMENT 'Amount awarded, as published. 0 is no bounty or an undisclosed one',
    url String ALIAS concat('https://hackerone.com/reports/', toString(id)) COMMENT 'The report itself'
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
