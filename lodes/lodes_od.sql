-- LODES: every commute in the United States, as a count of jobs between two census blocks.
--
-- The Longitudinal Employer-Household Dynamics program links state unemployment-insurance wage
-- records to the Census Bureau's business register, which means it sees where almost every job in
-- the country is worked and where the person who holds it lives. The Origin-Destination files are
-- that, aggregated to census blocks: 2002 to 2023, about eight million blocks, three billion
-- origin-destination pairs.
--
--     -- Where do the people who work in Manhattan live? (county 36061)
--     SELECT x.ctyname AS home_county, sum(o.S000) AS jobs
--     FROM datasets.lodes_od o
--     INNER JOIN datasets.lodes_xwalk x ON x.tabblk2020 = o.h_geocode
--     WHERE o.year = 2023 AND intDiv(o.w_geocode, 10000000000) = 36061
--     GROUP BY home_county ORDER BY jobs DESC LIMIT 20
--
-- MAIN AND AUX ARE COMPLEMENTS, NOT DUPLICATES. The files are organised by the state the job is
-- worked in. `main` holds pairs where the worker also lives in that state; `aux` holds pairs
-- where they live outside it. Neither contains the other, and the union over all states is every
-- job exactly once - so summing both is right, unlike the aggregate columns next door. Someone
-- commuting from New Jersey to Manhattan is in New York's `aux` file and in no other.
--
-- THE SEGMENT COLUMNS ARE PARTITIONS OF S000, NOT EXTRAS. SA01+SA02+SA03 = S000, and so do the
-- SE and SI groups. Adding them to a sum counts the same job four times.
--
-- GEOCODES ARE 15-DIGIT 2020 CENSUS BLOCK GEOIDS STORED AS NUMBERS, which loses the leading zero
-- that Alabama through Connecticut need. That is deliberate: a UInt64 joins and compresses far
-- better than a FixedString(15), and the digits are positional, so integer division gets you the
-- geography without a crosswalk - intDiv(geocode, 1e10) is the county FIPS, intDiv(geocode, 1e4)
-- the tract. Use leftPad(toString(w_geocode), 15, '0') when you need to print one.
ATTACH TABLE datasets.lodes_od UUID 'be779e71-2194-51b1-9762-c08f15f2986f'
(
    year UInt16,
    -- The state the job is WORKED in, which is how the files are organised. Lower-case postal
    -- abbreviation, plus 'pr' for Puerto Rico.
    state LowCardinality(String),
    -- 'main' - worker lives in `state` too; 'aux' - worker lives in another state. Complements.
    part LowCardinality(String),
    w_geocode UInt64,                           -- workplace census block, 2020 vintage
    h_geocode UInt64,                           -- residence census block, 2020 vintage
    S000 UInt32,                                -- total jobs
    SA01 UInt32,                                -- worker aged 29 or younger
    SA02 UInt32,                                -- aged 30 to 54
    SA03 UInt32,                                -- aged 55 or older
    SE01 UInt32,                                -- earning $1,250/month or less
    SE02 UInt32,                                -- earning $1,251 to $3,333/month
    SE03 UInt32,                                -- earning more than $3,333/month
    SI01 UInt32,                                -- goods producing industries
    SI02 UInt32,                                -- trade, transportation and utilities
    SI03 UInt32                                 -- all other services
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- Year first, since a vintage is the unit this is loaded and queried in. Then the workplace
-- block: "who works here and where do they come from" is the question this file is published to
-- answer, and the reverse is answered by lodes_rac or by a scan.
ORDER BY (year, w_geocode, h_geocode)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
