-- Every event of organised violence UCDP has recorded since 1989: one row per event, a day (or a
-- span of days) and a place, with the deaths it caused.
--
-- The UCDP Georeferenced Event Dataset (GED) is the event-level foundation of everything else
-- UCDP publishes. An event is "an incident where armed force was used by an organised actor
-- against another organised actor, or against civilians, resulting in at least one direct death
-- at a specific location and a specific date". It is coded from news reports, NGO and
-- government sources, and each event belongs to a dyad (side_a against side_b) within a
-- conflict of one of three types:
--
--     type_of_violence 1  state-based: at least one side is the government of a state
--                      2  non-state: two organised groups, neither a government
--                      3  one-sided: an organised actor against unarmed civilians
--
--     SELECT toYear(date_start) AS year, sum(best) AS deaths
--     FROM datasets.ucdp_ged WHERE country = 'Ukraine' GROUP BY year ORDER BY year
--
-- `best` is UCDP's best estimate of the deaths, between `low` and `high`; deaths_a, deaths_b,
-- deaths_civilians and deaths_unknown split `best` by who died. where_prec (1 exact location to
-- 7 only the country or a sea) and date_prec (1 exact day to 5 a span longer than a month) say
-- how far to trust the point and the date. Only events of dyads that crossed 25 battle deaths in
-- some calendar year are in GED; `active_year` marks the events of the years they did.
--
-- This is the current yearly release (see ucdp_files). GED stops at the end of the previous year;
-- the months since are in ucdp_ged_candidate.
--
-- Uppsala Conflict Data Program, CC BY 4.0. Cite: Davies, Pettersson & Öberg (2026), Organized
-- violence 1989-2025, Journal of Peace Research; Sundberg & Melander (2013), Introducing the UCDP
-- Georeferenced Event Dataset, Journal of Peace Research 50(4).
ATTACH TABLE datasets.ucdp_ged UUID '6cd9d730-5cdf-56ba-a1bf-094d52c94c45'
(
    id UInt64 COMMENT 'UCDP event id, the same in candidate releases and in GED',
    relid String COMMENT 'Readable id: country-year-type-dyad-sequence',
    year UInt16,
    active_year Bool COMMENT 'The dyad crossed 25 battle deaths in this calendar year',
    code_status LowCardinality(String),
    type_of_violence UInt8 COMMENT '1 state-based, 2 non-state, 3 one-sided',
    conflict_dset_id String COMMENT 'Conflict id in the yearly datasets (ucdp_conflicts.conflict_id for state-based)',
    conflict_new_id UInt32,
    conflict_name String,
    dyad_dset_id String COMMENT 'Dyad id in the yearly datasets',
    dyad_new_id UInt32,
    dyad_name String,
    side_a_dset_id String,
    side_a_new_id UInt32 COMMENT 'ucdp_actors.actor_id',
    side_a String,
    side_b_dset_id String,
    side_b_new_id UInt32 COMMENT 'ucdp_actors.actor_id; 1 is civilians',
    side_b String,
    number_of_sources Int16 COMMENT '-1 for events coded before UCDP counted sources',
    source_article String,
    source_office String,
    source_date String COMMENT 'Semicolon-separated dates of the source articles',
    source_headline String,
    source_original String,
    where_prec UInt8 COMMENT '1 exact location ... 7 only the country or a sea',
    where_coordinates String COMMENT 'The place the coordinates are for',
    where_description String,
    adm_1 String,
    adm_2 String,
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    geom_wkt String,
    priogrid_gid Int32 COMMENT 'PRIO-GRID cell (0.5 degree); -1 for the few candidate events with no coordinates',
    country LowCardinality(String),
    country_id Nullable(UInt16) COMMENT 'Gleditsch-Ward country code',
    region LowCardinality(String),
    event_clarity UInt8 COMMENT '1 a single clear event, 2 an aggregate of several',
    date_prec UInt8 COMMENT '1 exact day ... 5 a span longer than a month',
    date_start Date,
    date_end Date,
    deaths_a UInt32,
    deaths_b UInt32,
    deaths_civilians UInt32,
    deaths_unknown UInt32,
    best UInt32 COMMENT 'Best estimate of deaths: deaths_a + deaths_b + deaths_civilians + deaths_unknown',
    high UInt32,
    low UInt32,
    gwnoa String COMMENT 'Gleditsch-Ward code(s) of side_a; semicolon-separated when several',
    gwnob String
)
ENGINE = MergeTree
ORDER BY (country, date_start, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
