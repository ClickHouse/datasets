-- The UCDP Battle-Related Deaths Dataset at conflict level: the battle deaths of each state-based
-- conflict in each year it was active, since 1989 - ucdp_battle_deaths summed over the dyads of
-- the conflict, with `dyad_ids` listing them.
--
--     SELECT conflict_id, any(location_inc), sum(bd_best) AS deaths
--     FROM datasets.ucdp_battle_deaths_conflict GROUP BY conflict_id ORDER BY deaths DESC LIMIT 10
--
-- Uppsala Conflict Data Program, CC BY 4.0. Cite: Davies, Pettersson & Öberg (2026), Organized
-- violence 1989-2025, Journal of Peace Research.
ATTACH TABLE datasets.ucdp_battle_deaths_conflict UUID '4068e484-f5c0-5b0e-8a49-7b1a08f3d964'
(
    conflict_id UInt32,
    dyad_ids Array(UInt32) COMMENT 'The dyads whose deaths are summed in this row',
    location_inc String,
    side_a String,
    side_a_id Array(UInt32),
    side_a_2nd String,
    side_b String,
    side_b_id Array(UInt32),
    side_b_2nd String,
    incompatibility UInt8,
    territory_name String,
    year UInt16,
    bd_best UInt32,
    bd_low UInt32,
    bd_high UInt32,
    type_of_conflict UInt8,
    battle_location String,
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
ORDER BY (conflict_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
