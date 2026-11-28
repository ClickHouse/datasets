-- The UCDP/PRIO Armed Conflict Dataset: one row per state-based armed conflict per year it was
-- active, 1946 to last year.
--
-- An armed conflict here is "a contested incompatibility that concerns government and/or
-- territory where the use of armed force between two parties, of which at least one is the
-- government of a state, results in at least 25 battle-related deaths in a calendar year". This is
-- the dataset behind most published counts of wars and conflicts since 1946.
--
--     -- Active conflicts per year, and how many of them were wars (1,000+ deaths).
--     SELECT year, count() AS conflicts, countIf(intensity_level = 2) AS wars
--     FROM datasets.ucdp_conflicts GROUP BY year ORDER BY year
--
-- Codes: incompatibility 1 territory, 2 government, 3 both. type_of_conflict 1 extrasystemic
-- (colonial), 2 interstate, 3 intrastate, 4 internationalised intrastate (foreign troops on one
-- side). intensity_level 1 is 25-999 battle deaths in the year, 2 is 1,000 or more;
-- cumulative_intensity 1 means the conflict has passed 1,000 deaths since it began. The *_prec
-- columns rate the precision of the dates (1 exact day to 5 only the year). The gwno_* columns
-- are Gleditsch-Ward country codes, region is 1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5
-- Americas; both are arrays because a side or a conflict can span several.
--
-- Uppsala Conflict Data Program and PRIO, CC BY 4.0. Cite: Gleditsch et al. (2002), Armed
-- Conflict 1946-2001: A New Dataset, Journal of Peace Research 39(5); Davies, Pettersson & Öberg
-- (2026), Journal of Peace Research.
ATTACH TABLE datasets.ucdp_conflicts UUID 'bc1a6fe5-5eeb-5c9f-b821-f2f8a7580544'
(
    conflict_id UInt32,
    location String COMMENT 'The government side(s) country',
    side_a String,
    side_a_id Array(UInt32) COMMENT 'ucdp_actors.actor_id',
    side_a_2nd String COMMENT 'States supporting side A with troops',
    side_b String,
    side_b_id Array(UInt32),
    side_b_2nd String,
    incompatibility UInt8 COMMENT '1 territory, 2 government, 3 both',
    territory_name String,
    year UInt16,
    intensity_level UInt8 COMMENT '1: 25-999 battle deaths in the year, 2: 1,000 or more',
    cumulative_intensity UInt8 COMMENT '1 once the conflict has passed 1,000 deaths in total',
    type_of_conflict UInt8 COMMENT '1 extrasystemic, 2 interstate, 3 intrastate, 4 internationalised intrastate',
    start_date Date32 COMMENT 'The first battle-related death of the conflict',
    start_prec UInt8,
    start_date2 Date32 COMMENT 'The date the conflict (this episode) first reached 25 deaths in a year',
    start_prec2 UInt8,
    ep_end UInt8 COMMENT '1 if an episode of the conflict ended this year',
    ep_end_date Nullable(Date32),
    ep_end_prec Nullable(UInt8),
    gwno_a Array(UInt16),
    gwno_a_2nd Array(UInt16),
    gwno_b Array(UInt16),
    gwno_b_2nd Array(UInt16),
    gwno_loc Array(UInt16),
    region Array(UInt8) COMMENT '1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5 Americas',
    version String COMMENT 'UCDP release, e.g. 26.1'
)
ENGINE = MergeTree
ORDER BY (conflict_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
