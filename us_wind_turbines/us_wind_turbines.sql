-- The US Wind Turbine Database: every utility-scale wind turbine in the United States.
--
-- 77,839 turbines, one row each, located to within a few metres and tagged with the project
-- they belong to, their manufacturer and model, hub height, rotor diameter and nameplate
-- capacity. Built by the USGS, Lawrence Berkeley National Laboratory and the American Clean
-- Power Association from FAA obstruction filings, EIA plant records and visual confirmation
-- against aerial imagery. Public domain.
--
--     -- How US wind capacity was built out, and how turbines grew.
--     SELECT project_year, count() AS turbines,
--            round(sum(turbine_capacity_kw) / 1000) AS mw_added,
--            round(avg(turbine_capacity_kw)) AS avg_turbine_kw,
--            round(avg(hub_height_m)) AS avg_hub_height_m
--     FROM datasets.us_wind_turbines WHERE project_year > 0
--     GROUP BY project_year ORDER BY project_year
--
-- THE TWO CAPACITY COLUMNS ARE IN DIFFERENT UNITS. `turbine_capacity_kw` is kilowatts and
-- `project_capacity_mw` is megawatts - a 4,200 kW turbine in a 250 MW project. Adding them, or
-- summing both expecting the same scale, is out by a factor of a thousand. And
-- project_capacity_mw is repeated on every turbine of the project, so summing it over turbines
-- counts the project once per turbine: for installed capacity, sum turbine_capacity_kw, or take
-- any() of project_capacity_mw grouped by project.
--
-- ABOUT 6% OF TURBINES HAVE NO SPECIFICATION. Manufacturer, model, capacity, hub height and
-- rotor diameter are each missing for 6-7% of rows - the turbine was confirmed from imagery but
-- never matched to a model. Those columns are Nullable so that avg() skips them instead of
-- averaging in zeroes. `attribute_confidence` and `location_confidence` are the project's own
-- 1-to-3 quality flags and say which rows to trust.
--
-- The coordinates are the turbine itself, not the project centroid, which is what makes this
-- usable for anything spatial - viewshed, setback, wake interference, bird strike.
ATTACH TABLE datasets.us_wind_turbines UUID 'ac24af1c-a99d-50c1-8acf-4d5670002769'
(
    case_id UInt32,                             -- the database's own stable turbine id
    -- Identifiers into the agencies this was assembled from. faa_ors and faa_asn are the FAA
    -- obstruction records; eia_id is the EIA plant code, which is how this joins to generation.
    faa_ors String,
    faa_asn String,
    eia_id UInt32,                              -- 0 where the turbine is not matched to a plant
    usgs_pr_id UInt32,                          -- legacy USGS id, absent for half the rows
    state LowCardinality(String),
    county LowCardinality(String),
    fips LowCardinality(String),                -- county FIPS, 5 digits
    project_name String,
    project_year UInt16,                        -- year the project came online; 0 if unknown
    project_turbines UInt16,                    -- turbines in the project
    project_capacity_mw Nullable(Float64),      -- MEGAWATTS, and repeated on every turbine
    manufacturer LowCardinality(String),
    model LowCardinality(String),
    turbine_capacity_kw Nullable(UInt32),       -- KILOWATTS. See above.
    hub_height_m Nullable(Float64),
    rotor_diameter_m Nullable(Float64),
    rotor_swept_area_m2 Nullable(Float64),
    total_height_m Nullable(Float64),           -- hub height plus one blade
    is_retrofit Bool,                           -- the turbine was rebuilt on an existing site
    retrofit_year UInt16,                       -- 0 unless is_retrofit
    is_offshore Bool,
    attribute_confidence UInt8,                 -- 1 low to 3 high; how sure the specs are
    location_confidence UInt8,                  -- 1 low to 3 high; how sure the coordinates are
    image_date Nullable(Date),                  -- the imagery the location was confirmed against
    image_source LowCardinality(String),
    longitude Float64,
    latitude Float64
)
ENGINE = MergeTree
-- No PARTITION BY. 78,000 rows.
-- By state and project, because "the turbines in this state" and "this wind farm" are the two
-- questions, and it puts a project's turbines next to each other.
ORDER BY (state, project_name, case_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
