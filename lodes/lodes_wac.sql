-- LODES Workplace Area Characteristics: what kind of work happens in each census block.
--
-- One row per (year, workplace block): how many jobs are worked there, broken down by the age,
-- earnings, industry, race, ethnicity, education and sex of the people doing them - and, uniquely
-- to this file, by the age and size of the firm employing them.
--
--     -- The densest employment blocks in America, and what they do.
--     SELECT leftPad(toString(w_geocode), 15, '0') AS block, C000 AS jobs,
--            CNS10 AS finance, CNS12 AS professional, CNS16 AS health
--     FROM datasets.lodes_wac WHERE year = 2023 ORDER BY jobs DESC LIMIT 20
--
-- EVERY BREAKDOWN IS A PARTITION OF C000, not an addition to it - see lodes_rac.sql.
--
-- EXCEPT FIRM AGE AND FIRM SIZE, WHICH ARE EMPTY. CFA01..CFA05 and CFS01..CFS05 are in the header
-- of every LODES8 workplace file and are zero in every row of every state, year and job type
-- checked - California, Texas, New York and Rhode Island, 2010 through 2023, JT00 and JT01. LEHD
-- publishes the columns and does not populate them. They are kept because they are what the
-- source publishes, and the monitor asserts they are still zero, so that if LEHD ever fills them
-- in the check fails and this comment gets corrected rather than quietly going stale.
ATTACH TABLE datasets.lodes_wac UUID '4f5c0158-fb50-50eb-b737-7bf2a6e6cdf4'
(
    year UInt16,
    state LowCardinality(String),               -- lower-case postal abbreviation; 'pr' for Puerto Rico
    w_geocode UInt64,                           -- census block, 2020 vintage
    C000 UInt32,                                -- total jobs
    CA01 UInt32,                                -- aged 29 or younger
    CA02 UInt32,                                -- aged 30 to 54
    CA03 UInt32,                                -- aged 55 or older
    CE01 UInt32,                                -- earning $1,250/month or less
    CE02 UInt32,                                -- earning $1,251 to $3,333/month
    CE03 UInt32,                                -- earning more than $3,333/month
    -- Jobs by NAICS sector. These twenty sum to C000.
    CNS01 UInt32,                                -- agriculture, forestry, fishing and hunting
    CNS02 UInt32,                                -- mining, quarrying, oil and gas
    CNS03 UInt32,                                -- utilities
    CNS04 UInt32,                                -- construction
    CNS05 UInt32,                                -- manufacturing
    CNS06 UInt32,                                -- wholesale trade
    CNS07 UInt32,                                -- retail trade
    CNS08 UInt32,                                -- transportation and warehousing
    CNS09 UInt32,                                -- information
    CNS10 UInt32,                                -- finance and insurance
    CNS11 UInt32,                                -- real estate and rental and leasing
    CNS12 UInt32,                                -- professional, scientific and technical services
    CNS13 UInt32,                                -- management of companies and enterprises
    CNS14 UInt32,                                -- administrative, support, waste management and remediation
    CNS15 UInt32,                                -- educational services
    CNS16 UInt32,                                -- health care and social assistance
    CNS17 UInt32,                                -- arts, entertainment and recreation
    CNS18 UInt32,                                -- accommodation and food services
    CNS19 UInt32,                                -- other services except public administration
    CNS20 UInt32,                                -- public administration
    -- Race, as the Census Bureau codes it. CR01..CR05 and CR07 sum to C000; there is no
    -- CR06 in the published files.
    CR01 UInt32,                                -- White alone
    CR02 UInt32,                                -- Black or African American alone
    CR03 UInt32,                                -- American Indian or Alaska Native alone
    CR04 UInt32,                                -- Asian alone
    CR05 UInt32,                                -- Native Hawaiian or Other Pacific Islander alone
    CR07 UInt32,                                -- two or more races
    CT01 UInt32,                                -- not Hispanic or Latino
    CT02 UInt32,                                -- Hispanic or Latino
    -- Educational attainment, counted only for workers aged 30 and over; these four sum to
    -- CA02 + CA03 rather than to C000.
    CD01 UInt32,                                -- less than high school
    CD02 UInt32,                                -- high school, no college
    CD03 UInt32,                                -- some college or associate degree
    CD04 UInt32,                                -- bachelor's degree or higher
    CS01 UInt32,                                -- male
    CS02 UInt32,                                -- female
    -- Firm age and firm size, which only the workplace file has - and which LODES8 publishes as
    -- all zeros. See above before using them.
    CFA01 UInt32,                               -- firm aged 0-1 years
    CFA02 UInt32,                               -- 2-3 years
    CFA03 UInt32,                               -- 4-5 years
    CFA04 UInt32,                               -- 6-10 years
    CFA05 UInt32,                               -- 11 or more years
    CFS01 UInt32,                               -- firm with 0-19 employees
    CFS02 UInt32,                               -- 20-49
    CFS03 UInt32,                               -- 50-249
    CFS04 UInt32,                               -- 250-499
    CFS05 UInt32,                               -- 500 or more
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (year, w_geocode)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
