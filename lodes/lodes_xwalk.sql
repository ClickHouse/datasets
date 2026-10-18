-- Every census block in the United States, and every geography it belongs to.
--
-- 8,180,866 blocks, each with its state, county, tract, block group, metropolitan area, ZCTA,
-- place, county subdivision, congressional district, state legislative districts, school
-- district, economic development region, tribal area, military installation and workforce
-- investment board - with names, not just codes - plus the block's centroid.
--
-- This is what makes the rest of LODES usable. The OD, RAC and WAC files are keyed on a 15-digit
-- block code and nothing else; every question anyone actually asks is about counties, metros or
-- neighbourhoods.
--
--     -- A commute map: jobs between metropolitan areas.
--     SELECT hw.cbsaname AS work_metro, hh.cbsaname AS home_metro, sum(o.S000) AS jobs
--     FROM datasets.lodes_od o
--     INNER JOIN datasets.lodes_xwalk hw ON hw.tabblk2020 = o.w_geocode
--     INNER JOIN datasets.lodes_xwalk hh ON hh.tabblk2020 = o.h_geocode
--     WHERE o.year = 2023 AND hw.cbsa != hh.cbsa
--     GROUP BY work_metro, home_metro ORDER BY jobs DESC LIMIT 25
--
-- IT IS THE NATIONAL FILE, not fifty-two state ones. LEHD publishes a crosswalk per state and one
-- for the whole country; they are the same rows, so only the national file is loaded and a block
-- appears exactly once.
--
-- THE CODES ARE STRINGS BECAUSE SOME OF THEM ARE NOT NUMBERS. `stusps` is 'RI'; `cbsa` is a
-- five-digit code with no leading zeros but `stplc` has them; tribal and military codes are
-- alphanumeric. Only `tabblk2020` is numeric, because it is the join key and because its digits
-- are positional - see lodes_od.sql.
ATTACH TABLE datasets.lodes_xwalk UUID '59ff876d-285b-59e8-b9cf-57766b285bc5'
(
    tabblk2020 UInt64,                          -- 15-digit 2020 census block GEOID
    st LowCardinality(String),                  -- state FIPS, '01'..'72'
    stusps LowCardinality(String),              -- 'AL'..'WY', 'PR'
    stname LowCardinality(String),
    cty LowCardinality(String),                 -- county FIPS, 5 digits
    ctyname LowCardinality(String),
    trct String,                                -- census tract, 11 digits
    trctname String,
    bgrp String,                                -- block group, 12 digits
    bgrpname String,
    cbsa LowCardinality(String),                -- metropolitan/micropolitan statistical area
    cbsaname LowCardinality(String),
    zcta LowCardinality(String),                -- ZIP code tabulation area
    zctaname LowCardinality(String),
    stplc LowCardinality(String),               -- incorporated place or census designated place
    stplcname LowCardinality(String),
    ctycsub LowCardinality(String),             -- county subdivision
    ctycsubname LowCardinality(String),
    stcd119 LowCardinality(String),             -- congressional district, 119th Congress
    stcd119name LowCardinality(String),
    stsldl LowCardinality(String),              -- state legislative district, lower chamber
    stsldlname LowCardinality(String),
    stsldu LowCardinality(String),              -- state legislative district, upper chamber
    stslduname LowCardinality(String),
    stschool LowCardinality(String),            -- unified school district
    stschoolname LowCardinality(String),
    stsecon LowCardinality(String),             -- state economic development region
    stseconname LowCardinality(String),
    trib LowCardinality(String),                -- tribal area
    tribname LowCardinality(String),
    tsub LowCardinality(String),                -- tribal subdivision
    tsubname LowCardinality(String),
    stanrc LowCardinality(String),              -- Alaska Native regional corporation
    stanrcname LowCardinality(String),
    mil LowCardinality(String),                 -- military installation
    milname LowCardinality(String),
    stwib LowCardinality(String),               -- workforce investment board
    stwibname LowCardinality(String),
    -- The block's internal point, which is a point guaranteed to fall inside the block rather
    -- than its centroid - they differ for anything crescent-shaped, which coastal blocks are.
    blklatdd Float64,
    blklondd Float64
)
ENGINE = MergeTree
PARTITION BY tuple()
ORDER BY tabblk2020
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
