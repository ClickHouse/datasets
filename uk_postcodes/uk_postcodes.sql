-- The ONS Postcode Directory: every UK postcode ever issued, with coordinates.
--
-- 2.73 million postcodes, each placed by latitude and longitude and by OS grid reference, and
-- tagged with the forty-odd administrative and statistical geographies the UK slices itself
-- into - local authority, ward, parliamentary constituency, health board, travel-to-work area,
-- output area, index of multiple deprivation. Published quarterly by the Office for National
-- Statistics under the Open Government Licence.
--
-- This is the table that makes [uk_price_paid](../uk_price_paid/) mappable: that dataset has
-- postcodes and no coordinates.
--
--     SELECT round(avg(p.price)) AS avg_price, any(c.latitude), any(c.longitude)
--     FROM datasets.uk_price_paid AS p
--     INNER JOIN datasets.uk_postcodes AS c
--             ON c.postcode = concat(p.postcode1, ' ', p.postcode2)
--     WHERE p.date >= '2024-01-01' GROUP BY c.local_authority_code
--
-- A third of these postcodes no longer exist. 918,726 of 2.73 million carry a `terminated`
-- date - postcodes are retired when streets are redeveloped or rounds are reorganised - and
-- they are kept here because a 1998 house sale happened at a 1998 postcode. For "where can post
-- be delivered today" the filter is `terminated IS NULL`; for joining historical records it is
-- no filter at all. Taking the 2.73 million as current postcodes overstates the UK by half.
--
-- 24,265 POSTCODES HAVE NO LOCATION, AND THE SOURCE SPELLS THAT 99.999999. ONS writes
-- latitude 99.999999 and longitude 0.0 for a postcode with no grid reference - mostly Northern
-- Irish and offshore ones - which is a real coordinate near the North Pole as far as any map is
-- concerned. They are NULL here, and `grid_quality` (the source's own positional quality flag,
-- 1 best and 9 "no grid reference") says why.
--
-- The column names upstream carry a vintage and change every release. In May 2026 the local
-- authority column was `lad25cd`; in August 2026 it is `lad26cd`, along with six other renames
-- and two new columns. The names here are stable and the loader matches the source by pattern -
-- see lib.sh. Where a year is genuinely meaningful, because several vintages coexist, it is
-- kept: output areas, LSOAs, MSOAs and the deprivation indices exist side by side for 2001,
-- 2011 and 2021 and are not interchangeable.
--
-- 'S99999999', 'E99999999', 'W99999999' AND 'N99999999' MEAN "NOT APPLICABLE". They are not
-- codes to join on; the leading letter is the nation. A postcode in Scotland has
-- 'S99999999' for the English-only geographies, which is information, so they are kept as
-- published rather than emptied.
ATTACH TABLE datasets.uk_postcodes UUID 'a54fae7a-2135-5c63-a6db-ddce8f84ab5e'
(
    -- The variable-length form with a single space: 'AB1 0AA', 'SW1A 1AA'. This is the form
    -- people write and the one to join on.
    postcode String,
    postcode7 String,                           -- fixed 7 characters, space-padded
    postcode8 String,                           -- fixed 8 characters
    release LowCardinality(String),             -- the ONS edition these rows came from, 'AUGUST_2026'
    introduced Date,                            -- first of the month it was introduced
    terminated Nullable(Date),                  -- NULL if still in use; see above
    latitude Nullable(Float64),                 -- NULL where the source has no grid reference
    longitude Nullable(Float64),
    easting UInt32,                             -- OS grid, metres; 0 where unknown
    northing UInt32,
    -- The source's positional quality: 1 = within the building, 9 = no grid reference at all.
    grid_quality UInt8,
    user_type UInt8,                            -- 0 small user, 1 large user (its own postcode)
    -- The administrative geographies, current vintage. Codes, not names - ONS publishes the
    -- lookup tables separately. '*99999999' means not applicable.
    country_code LowCardinality(String),        -- E92/W92/S92/N92
    region_code LowCardinality(String),
    county_code LowCardinality(String),
    county_electoral_division LowCardinality(String),
    local_authority_code LowCardinality(String),
    ward_code LowCardinality(String),
    parish_code LowCardinality(String),
    constituency_code LowCardinality(String),   -- Westminster parliamentary constituency
    european_electoral_region LowCardinality(String),
    travel_to_work_area LowCardinality(String),
    itl_code LowCardinality(String),            -- the UK's replacement for NUTS
    built_up_area_code LowCardinality(String),
    national_park_code LowCardinality(String),
    police_force_area_code LowCardinality(String),
    lep_code_1 LowCardinality(String),          -- local enterprise partnership
    lep_code_2 LowCardinality(String),
    -- Health geographies, which are reorganised more often than anything else here.
    health_authority_code LowCardinality(String),
    nhs_region_code LowCardinality(String),
    sub_icb_location_code LowCardinality(String),
    icb_code LowCardinality(String),
    cancer_alliance_code LowCardinality(String),
    primary_care_org LowCardinality(String),
    -- Census geographies. THE YEAR IS PART OF THE NAME because the 2001, 2011 and 2021 output
    -- areas are different partitions of the country and a time series across them is not a time
    -- series. lsoa21 is the one to use for anything current.
    output_area_2001 LowCardinality(String),
    lsoa_2001 LowCardinality(String),
    msoa_2001 LowCardinality(String),
    output_area_2011 LowCardinality(String),
    lsoa_2011 LowCardinality(String),
    msoa_2011 LowCardinality(String),
    workplace_zone_2011 LowCardinality(String),
    output_area_2021 LowCardinality(String),
    lsoa_2021 LowCardinality(String),
    msoa_2021 LowCardinality(String),
    -- Classifications and indices, also per census vintage.
    rural_urban_2001 LowCardinality(String),
    rural_urban_2011 LowCardinality(String),
    rural_urban_2021 LowCardinality(String),
    oac_2001 LowCardinality(String),            -- output area classification
    oac_2011 LowCardinality(String),
    oac_2021 LowCardinality(String),
    -- Rank within England's ~32,844 LSOAs, 1 = most deprived. Separate vintages, not comparable.
    imd_rank_2020 UInt32,
    imd_rank_2025 UInt32,
    -- Older geographies ONS still carries.
    standard_statistical_region LowCardinality(String),
    learning_skills_council LowCardinality(String),
    statistical_ward_2005 LowCardinality(String),
    census_area_stats_ward_2003 LowCardinality(String)
)
ENGINE = MergeTree
-- No PARTITION BY. Every partition is a separate set of objects to create, merge and delete on a
-- disk that manages a few object operations a second, and parts never merge across a partition
-- boundary - so the column that would have been the partition key goes at the front of the sort
-- key instead, where it prunes just as well and costs nothing.
-- By postcode, because every use of this table is a lookup or a join on one. Postcodes sort
-- geographically by accident of how they were allocated, so this also groups neighbours together.
ORDER BY postcode
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
