-- The UCDP Dyadic Dataset: the state-based conflicts of ucdp_conflicts broken down into their
-- pairs of opponents, one row per dyad per active year, 1946 to last year.
--
-- A conflict can have many dyads - a government fighting several rebel groups at once, each its
-- own dyad - and a dyad is active in a year when that pair alone crossed 25 battle deaths.
--
--     -- The conflicts with the most distinct opponents over their lifetime.
--     SELECT conflict_id, any(location), uniqExact(dyad_id) AS dyads, min(year), max(year)
--     FROM datasets.ucdp_dyads GROUP BY conflict_id ORDER BY dyads DESC LIMIT 10
--
-- Codes are those of ucdp_conflicts. Uppsala Conflict Data Program, CC BY 4.0. Cite: Harbom,
-- Melander & Wallensteen (2008), Dyadic Dimensions of Armed Conflict, 1946-2007, Journal of
-- Peace Research 45(5).
ATTACH TABLE datasets.ucdp_dyads UUID 'a3dd51a8-606f-501a-91bb-8ae3214483f0'
(
    dyad_id UInt32,
    conflict_id UInt32,
    location String,
    side_a String,
    side_a_id Array(UInt32),
    side_a_2nd String,
    side_b String,
    side_b_id Array(UInt32),
    side_b_2nd String,
    incompatibility UInt8 COMMENT '1 territory, 2 government, 3 both',
    territory_name String,
    year UInt16,
    intensity_level UInt8 COMMENT '1: 25-999 battle deaths in the year, 2: 1,000 or more',
    type_of_conflict UInt8 COMMENT '1 extrasystemic, 2 interstate, 3 intrastate, 4 internationalised intrastate',
    start_date Date32,
    start_prec UInt8,
    start_date2 Date32,
    start_prec2 UInt8,
    gwno_a Array(UInt16),
    gwno_a_2nd Array(UInt16),
    gwno_b Array(UInt16),
    gwno_b_2nd Array(UInt16),
    gwno_loc Array(UInt16),
    region Array(UInt8),
    version String
)
ENGINE = MergeTree
ORDER BY (dyad_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
