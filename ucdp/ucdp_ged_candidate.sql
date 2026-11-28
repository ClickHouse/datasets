-- Every UCDP Candidate release since 2018: the monthly near-real-time events, and the cumulative
-- re-issues of the year so far, each kept whole and labelled with its release.
--
-- GED is published once a year and stops at the end of the previous year. UCDP Candidate fills the
-- gap: a release a month with the events of the month just ended, coded from the same sources
-- with the same rules but without the year's review, plus a cumulative re-issue of the year so far
-- every quarter or so that revises what the monthly releases said. When the yearly GED comes out,
-- the candidate events of that year are superseded by it.
--
-- Every release is kept, so a candidate event can be followed from its first release to its final
-- form in GED (the `id` is the same):
--
--     -- What the current year looks like so far, release by release.
--     SELECT release, release_kind, period_start, period_end, count(), sum(best)
--     FROM datasets.ucdp_ged_candidate WHERE period_start >= '2026-01-01'
--     GROUP BY ALL ORDER BY period_end, release_kind
--
-- release_kind 'monthly' is version yy.0.m and covers month m of 20yy; 'cumulative' is
-- yy.01.yy.mm and covers January to month mm. A release also carries late-reported events from
-- before its period. Candidate-specific values: code_status other than 'Clear' flags what UCDP
-- still has to check, and the *_dset_id columns hold placeholders such as XXX490 for an actor or
-- conflict not yet in the yearly datasets.
--
-- The columns are those of ucdp_ged; see its comments.
--
-- Uppsala Conflict Data Program, CC BY 4.0. Cite: Hegre, Croicu, Eck & Högbladh (2020),
-- Introducing the UCDP Candidate Events Dataset, Research & Politics.
ATTACH TABLE datasets.ucdp_ged_candidate UUID '8b85e73a-4f8b-572a-bd3f-036f346b0bcf'
(
    release String COMMENT 'UCDP version: yy.0.m for a monthly release, yy.01.yy.mm for a cumulative one',
    release_kind LowCardinality(String) COMMENT 'monthly or cumulative',
    period_start Date COMMENT 'First day of the months the release covers',
    period_end Date COMMENT 'Last day of the months the release covers',
    id UInt64 COMMENT 'UCDP event id, the same in candidate releases and in GED',
    relid String,
    year UInt16,
    active_year Bool,
    code_status LowCardinality(String) COMMENT 'Clear, or what UCDP still has to check',
    type_of_violence UInt8 COMMENT '1 state-based, 2 non-state, 3 one-sided',
    conflict_dset_id String COMMENT 'May be a placeholder (XXX490) for a conflict not yet coded',
    conflict_new_id UInt32,
    conflict_name String,
    dyad_dset_id String,
    dyad_new_id UInt32,
    dyad_name String,
    side_a_dset_id String,
    side_a_new_id UInt32,
    side_a String,
    side_b_dset_id String,
    side_b_new_id UInt32,
    side_b String,
    number_of_sources Int16,
    source_article String,
    source_office String,
    source_date String,
    source_headline String,
    source_original String,
    where_prec UInt8,
    where_coordinates String,
    where_description String,
    adm_1 String,
    adm_2 String,
    latitude Nullable(Float64),
    longitude Nullable(Float64),
    geom_wkt String,
    priogrid_gid Int32,
    country LowCardinality(String),
    country_id Nullable(UInt16),
    region LowCardinality(String),
    event_clarity UInt8,
    date_prec UInt8,
    date_start Date,
    date_end Date,
    deaths_a UInt32,
    deaths_b UInt32,
    deaths_civilians UInt32,
    deaths_unknown UInt32,
    best UInt32,
    high UInt32,
    low UInt32,
    gwnoa String,
    gwnob String
)
ENGINE = MergeTree
ORDER BY (release, country, date_start, id)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
