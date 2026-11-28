-- The UCDP One-sided Violence Dataset: deliberate killing of unarmed civilians by a government or
-- a formally organised armed group, one row per actor per year since 1989 in which it killed at
-- least 25.
--
-- Extrajudicial killings in custody are excluded; so is anything that happened in battle.
--
--     SELECT actor_name, sum(best_fatality_estimate) AS civilians_killed, min(year), max(year)
--     FROM datasets.ucdp_onesided GROUP BY actor_name ORDER BY civilians_killed DESC LIMIT 20
--
-- The 1994 Rwandan genocide is the largest single entry by far, and UCDP's estimate for it is
-- deliberately conservative; see the codebook.
--
-- Uppsala Conflict Data Program, CC BY 4.0. Cite: Eck & Hultman (2007), Violence Against
-- Civilians in War, Journal of Peace Research 44(2).
ATTACH TABLE datasets.ucdp_onesided UUID '3fb7f628-1bd2-5070-8e42-1b8089dfa49f'
(
    conflict_id UInt32,
    dyad_id UInt32,
    actor_id UInt32 COMMENT 'ucdp_actors.actor_id',
    coalition_components Array(UInt32),
    actor_name String,
    actor_name_fulltext String,
    actor_name_mothertongue String,
    year UInt16,
    best_fatality_estimate UInt32,
    low_fatality_estimate UInt32,
    high_fatality_estimate UInt32,
    is_government_actor Bool,
    location String,
    gwno_location Array(UInt16),
    gwnoa Array(UInt16) COMMENT 'For a government actor, its Gleditsch-Ward code',
    region Array(UInt8) COMMENT '1 Europe, 2 Middle East, 3 Asia, 4 Africa, 5 Americas',
    version String
)
ENGINE = MergeTree
ORDER BY (actor_id, year)
SETTINGS disk = 'datasets', refresh_parts_interval = 21600;
