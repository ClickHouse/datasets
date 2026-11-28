-- Police stops in the United States: 230 million traffic and pedestrian stops by 89 state
-- patrols and city police departments, standardised by the Stanford Open Policing Project.
--
-- Each row is one stop. The project obtained the records through public-records requests, one
-- agency at a time, and cleaned them into one schema: who was stopped (age, race, sex), when and
-- where, why, whether they or their vehicle were searched, what was found, and the outcome. The
-- years differ by location, roughly 1999 to 2020; the project stopped collecting in 2020 and the
-- 2023 release updated 12 locations.
--
--     -- Search rates by race, Nashville.
--     SELECT subject_race, count() AS stops, round(avg(search_conducted), 4) AS search_rate
--     FROM datasets.open_policing_stops
--     WHERE location_id = 'tn_nashville' AND type = 'vehicular'
--     GROUP BY subject_race ORDER BY stops DESC
--
-- Coverage varies by location: a column the agency did not provide is NULL (or '' for text) for
-- every row of that location, so compare locations only on columns they all have.
-- open_policing_files lists the columns each location's file carried. The project's README
-- (github.com/stanford-policylab/opp/blob/master/data_readme.md) documents each location's
-- quirks and should be read before drawing conclusions from one.
--
-- Some identifying values were removed or digit-sanitised by the project for privacy: officer
-- ids are hashed, and dates of birth and names are not released. Location-specific columns the
-- project passed through are in `raw`, keyed by their name without the raw_ prefix.
--
-- Stanford Open Policing Project, Open Data Commons Attribution License (ODC-BY 1.0). Cite:
-- Pierson et al. (2020), A large-scale analysis of racial disparities in police stops across the
-- United States, Nature Human Behaviour 4.
ATTACH TABLE datasets.open_policing_stops UUID 'bef1f64b-8fdd-58e3-9bd4-55c32150c052'
(
    location_id LowCardinality(String) COMMENT 'The project''s name for the location: <state>_<city> or <state>_statewide',
    state LowCardinality(String) COMMENT 'Two-letter state code',
    city LowCardinality(String) COMMENT 'City, or Statewide for a state patrol',
    release Date COMMENT 'The repository release the location was taken from: 2020-04-01 or 2023-01-26',
    raw_row_number String COMMENT 'Row(s) of the agency''s raw data this stop came from; |-separated when several were merged',
    date Nullable(Date32) COMMENT 'Some agencies give only a year or quarter; the project then uses its first day',
    time String COMMENT 'HH:MM:SS, local time; empty when not given',
    location String COMMENT 'Free text: an address, an intersection, a highway mile marker',
    lat Nullable(Float64) COMMENT 'Given by the agency or geocoded by the project',
    lng Nullable(Float64),
    geocode_source LowCardinality(String) COMMENT 'GM Google Maps, SU Stanford geocoder; 2023 release only',
    county_name LowCardinality(String),
    neighborhood LowCardinality(String),
    beat LowCardinality(String),
    district LowCardinality(String),
    subdistrict LowCardinality(String),
    division LowCardinality(String),
    subdivision LowCardinality(String),
    police_grid_number LowCardinality(String),
    precinct LowCardinality(String),
    region LowCardinality(String),
    reporting_area LowCardinality(String),
    sector LowCardinality(String),
    subsector LowCardinality(String),
    substation LowCardinality(String),
    service_area LowCardinality(String),
    zone LowCardinality(String),
    subject_age Nullable(UInt16),
    subject_race LowCardinality(String) COMMENT 'white, black, hispanic, asian/pacific islander, other, unknown',
    subject_sex LowCardinality(String),
    officer_id_hash String COMMENT 'Stable within a location, not across locations',
    officer_age Nullable(UInt16),
    officer_race LowCardinality(String),
    officer_sex LowCardinality(String),
    officer_years_of_service Nullable(Int16),
    officer_assignment String,
    department_id String,
    department_name LowCardinality(String),
    unit String,
    type LowCardinality(String) COMMENT 'vehicular or pedestrian',
    disposition String COMMENT 'As recorded; varies widely between agencies',
    violation String COMMENT 'As recorded; several are joined with |',
    arrest_made Nullable(Bool),
    citation_issued Nullable(Bool),
    warning_issued Nullable(Bool),
    outcome LowCardinality(String) COMMENT 'The strictest of arrest, citation, summons, warning',
    contraband_found Nullable(Bool) COMMENT 'Only defined where a search was conducted',
    contraband_drugs Nullable(Bool),
    contraband_weapons Nullable(Bool),
    contraband_alcohol Nullable(Bool),
    contraband_other Nullable(Bool),
    frisk_performed Nullable(Bool),
    search_conducted Nullable(Bool),
    search_person Nullable(Bool),
    search_vehicle Nullable(Bool),
    search_basis LowCardinality(String) COMMENT 'k9, plain view, consent, probable cause, other',
    reason_for_arrest String,
    reason_for_frisk String,
    reason_for_search String,
    reason_for_stop String,
    speed Nullable(UInt16) COMMENT 'Recorded speed of the vehicle',
    posted_speed Nullable(UInt16),
    charged_speed Nullable(UInt16),
    use_of_force_description String,
    use_of_force_reason String,
    vehicle_color LowCardinality(String),
    vehicle_make LowCardinality(String),
    vehicle_model String,
    vehicle_type LowCardinality(String),
    vehicle_registration_state LowCardinality(String),
    vehicle_year Nullable(UInt32),
    notes String,
    raw Map(String, String) COMMENT 'Location-specific columns the project passed through, without the raw_ prefix; NA as in the file'
)
ENGINE = MergeTree
ORDER BY (location_id, date)
SETTINGS disk = 'datasets', allow_nullable_key = 1, refresh_parts_interval = 43200;
