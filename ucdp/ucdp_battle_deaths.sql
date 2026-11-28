-- The UCDP Battle-Related Deaths Dataset at dyad level: how many people were killed in the
-- fighting of each state-based dyad in each year it was active, since 1989.
--
-- Battle-related deaths are deaths caused by the warring parties in the course of combat -
-- soldiers and civilians alike - but not one-sided killings of civilians (ucdp_onesided) or
-- deaths from disease and famine. bd_best is the best estimate between bd_low and bd_high.
--
--     SELECT year, sum(bd_best) AS deaths FROM datasets.ucdp_battle_deaths
--     GROUP BY year ORDER BY year
--
-- ucdp_battle_deaths_conflict has the same figures summed per conflict. Codes are those of
-- ucdp_conflicts. Uppsala Conflict Data Program, CC BY 4.0. Cite: Davies, Pettersson & Öberg
-- (2026), Organized violence 1989-2025, Journal of Peace Research.
ATTACH TABLE datasets.ucdp_battle_deaths UUID 'e8771994-3ff8-57eb-9e2c-2a5e56b214e2'
(
    conflict_id UInt32,
    dyad_id UInt32,
    location_inc String COMMENT 'Location of the incompatibility (the government side)',
    side_a String,
    side_a_id Array(UInt32),
    side_a_2nd String,
    side_b String,
    side_b_id Array(UInt32),
    side_b_2nd String,
    incompatibility UInt8 COMMENT '1 territory, 2 government, 3 both',
    territory_name String,
    year UInt16,
    bd_best UInt32,
    bd_low UInt32,
    bd_high UInt32,
    type_of_conflict UInt8 COMMENT '1 extrasystemic, 2 interstate, 3 intrastate, 4 internationalised intrastate',
    battle_location String COMMENT 'Where the fighting was, which can differ from location_inc',
    gwno_a Array(UInt16),
    gwno_a_2nd Array(UInt16),
    gwno_b Array(UInt16),
    gwno_b_2nd Array(UInt16),
    gwno_loc Array(UInt16),
    gwno_battle Array(UInt16),
    region Array(UInt8),
    version String
)
ENGINE = MergeTree
ORDER BY (dyad_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
