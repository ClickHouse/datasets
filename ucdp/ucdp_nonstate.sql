-- The UCDP Non-State Conflict Dataset: fighting between organised groups where neither side is a
-- government, one row per dyad per active year since 1989.
--
-- Rebel group against rebel group, cartel against cartel, clan against clan - anything that
-- crossed 25 battle deaths in a year without a state being one of the two sides. `org` says how
-- the sides are organised: 1 formally organised groups, 2 supporters of political parties or
-- candidates, 3 groups sharing an ethnic, religious, national or tribal identity (communal
-- violence).
--
--     SELECT year, org, sum(best_fatality_estimate) AS deaths
--     FROM datasets.ucdp_nonstate GROUP BY year, org ORDER BY year, org
--
-- Uppsala Conflict Data Program, CC BY 4.0. Cite: Sundberg, Eck & Kreutz (2012), Introducing the
-- UCDP Non-State Conflict Dataset, Journal of Peace Research 49(2).
ATTACH TABLE datasets.ucdp_nonstate UUID '3a31aa01-ca11-57e4-abe7-4bc093c71674'
(
    conflict_id UInt32,
    dyad_id UInt32,
    org UInt8 COMMENT '1 formally organised groups, 2 party supporters, 3 communal identity groups',
    side_a_name String,
    side_a_name_fulltext String,
    side_a_name_mothertongue String,
    side_a_id UInt32 COMMENT 'ucdp_actors.actor_id',
    side_a_components Array(UInt32) COMMENT 'For an alliance, its member actors',
    side_a_2nd String,
    gwno_a_2nd Array(UInt16),
    side_b_name String,
    side_b_name_fulltext String,
    side_b_name_mothertongue String,
    side_b_id UInt32,
    side_b_components Array(UInt32),
    side_b_2nd String,
    gwno_b_2nd Array(UInt16),
    start_date Date32,
    start_prec UInt8,
    start_date2 Date32,
    start_prec2 UInt8,
    ep_end UInt8,
    ep_end_date Nullable(Date32),
    ep_end_prec Nullable(UInt8),
    year UInt16,
    best_fatality_estimate UInt32,
    low_fatality_estimate UInt32,
    high_fatality_estimate UInt32,
    location String,
    gwno_location Array(UInt16),
    region Array(UInt8) COMMENT '1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5 Americas',
    version String
)
ENGINE = MergeTree
ORDER BY (dyad_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
