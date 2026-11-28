-- The UCDP actor list: every government, rebel group, militia and communal group that appears as a
-- side anywhere in the UCDP datasets, with its names, its conflicts and its lineage.
--
-- actor_id is what the side ids of the other tables refer to (ucdp_ged.side_a_new_id,
-- ucdp_conflicts.side_a_id and so on). The lineage columns follow groups through splits,
-- mergers, alliances and renamings: splinter/name_prev/actor_id_prev for a group that broke away
-- from another, alliance/actor_id_alliance for a coalition's members, join_group/actor_id_group
-- for a group that joined another.
--
--     SELECT actor_id, name_data, name_orig_full_eng, location
--     FROM datasets.ucdp_actors WHERE name_data ILIKE '%Wagner%'
--
-- The source file is Windows-1252, not UTF-8; it is converted on load. Its 59 entirely empty rows
-- are dropped.
--
-- Uppsala Conflict Data Program, CC BY 4.0.
ATTACH TABLE datasets.ucdp_actors UUID 'c8c89612-788b-5595-90d4-43e8ce47f115'
(
    actor_id UInt32,
    name_data String COMMENT 'The name used in the datasets',
    name_orig String,
    name_orig_full String COMMENT 'Full name in the original language; n/a when there is none',
    name_orig_full_eng String,
    name_change Bool,
    new_name String,
    new_name_full_mother_tongue String,
    new_name_full_eng String,
    org UInt8 COMMENT 'Organisation type: 1 formal group, 2 party supporters, 3 communal group, 4 government',
    conflict_ids Array(UInt32) COMMENT 'State-based conflicts the actor took part in',
    dyad_ids Array(UInt32),
    primary_party Bool,
    os_ids Array(UInt32) COMMENT 'One-sided violence dyads',
    os_coalition Bool,
    os_coalition_ids Array(UInt32),
    ns_ids Array(UInt32) COMMENT 'Non-state dyads',
    ns_coalition Bool,
    ns_coalition_ids Array(UInt32),
    splinter Bool,
    name_prev String,
    actor_id_prev Array(UInt32),
    split_temp Bool,
    name_split_temp String,
    actor_id_split_temp Array(UInt32),
    alliance Bool,
    name_alliance String,
    actor_id_alliance Array(UInt32),
    join_group Bool,
    group_name String,
    actor_id_group Array(UInt32),
    location String,
    gwno_loc Array(UInt16),
    region Array(UInt8) COMMENT '1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5 Americas',
    version String
)
ENGINE = MergeTree
ORDER BY actor_id
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
