-- Everybody who appeared in a major-league game as a player, manager, coach or umpire: 27,000
-- people, with the dates their careers started and ended, where they were born and died, and
-- how they batted and threw.
--
-- From Retrosheet's biographical file. `id` is the key the rest of the collection uses:
-- retrosheet_plays.batter, the lineups and umpires in retrosheet_games, both sides of
-- retrosheet_ejections. The form is six letters of the surname, the first initial, and a
-- serial number - aardd001 is David Aardsma.
--
-- Empty dates mean the person did not hold that role, except where Retrosheet does not know a
-- birth or death date, which is common for the nineteenth century.
ATTACH TABLE datasets.retrosheet_people UUID '521ad596-5f5d-5595-843c-5dddfad65992'
(
    id String,
    last_name String,
    first_name String,
    nickname String,
    birth_date Nullable(Date32),
    birth_city String,
    birth_state LowCardinality(String),
    birth_country LowCardinality(String),
    play_debut Nullable(Date32),
    play_last_game Nullable(Date32),
    manager_debut Nullable(Date32),
    manager_last_game Nullable(Date32),
    coach_debut Nullable(Date32),
    coach_last_game Nullable(Date32),
    umpire_debut Nullable(Date32),
    umpire_last_game Nullable(Date32),
    death_date Nullable(Date32),
    death_city String,
    death_state LowCardinality(String),
    death_country LowCardinality(String),
    bats LowCardinality(String) COMMENT 'L, R or B for a switch hitter',
    throws LowCardinality(String),
    height_inches UInt16 COMMENT '0 where it is not recorded',
    weight_pounds UInt16,
    cemetery String,
    cemetery_city String,
    cemetery_state LowCardinality(String),
    cemetery_country LowCardinality(String),
    cemetery_note String,
    birth_name String,
    hall_of_fame LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY id
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
