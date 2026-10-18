-- LODES Residence Area Characteristics: who lives in each census block, counted by job.
--
-- One row per (year, residence block): how many jobs are held by people living there, broken down
-- by age, earnings, industry, race, ethnicity, education and sex. The companion to lodes_wac,
-- which counts the same jobs at the other end of the commute.
--
--     -- The most educated neighbourhoods in America, by block group.
--     SELECT intDiv(h_geocode, 1000) AS block_group,
--            sum(CD04) / sum(CD01 + CD02 + CD03 + CD04) AS degree_share, sum(C000) AS jobs
--     FROM datasets.lodes_rac WHERE year = 2023
--     GROUP BY block_group HAVING jobs > 500 ORDER BY degree_share DESC LIMIT 20
--
-- EVERY BREAKDOWN IS A PARTITION OF C000, not an addition to it. The three age groups sum to
-- C000; so do the three earnings bands, the twenty NAICS sectors, the six race categories, the
-- two ethnicity categories and the two sexes. Add them all together and you have counted each job
-- eight times. The one exception is education, which is published only for workers aged 30 and
-- over and therefore sums to CA02 + CA03.
ATTACH TABLE datasets.lodes_rac UUID 'fba6efb4-4040-567e-8bc2-9a8020927645'
(
    year UInt16,
    state LowCardinality(String),               -- lower-case postal abbreviation; 'pr' for Puerto Rico
    h_geocode UInt64,                           -- census block, 2020 vintage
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
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
PARTITION BY tuple()
ORDER BY (year, h_geocode)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
