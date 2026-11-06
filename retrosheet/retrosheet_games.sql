-- Every major-league game since 1871, one row each: who played, who won, the line score, the
-- team totals, the umpires, the managers and both starting lineups.
--
-- From Retrosheet's game logs. This is the only part of the archive that carries the final
-- score, so it is the game-level table even though the event files also describe games. The
-- game logs do not cover the Negro Leagues; about 2,200 of those games have play-by-play in
-- retrosheet_plays and no row here. See the dataset README.
--
-- Columns ending in _id hold Retrosheet person ids and join to retrosheet_people; park_id
-- joins to retrosheet_parks, and the team codes to retrosheet_teams.
ATTACH TABLE datasets.retrosheet_games UUID '209592fa-5122-5423-ba4c-33610d379a4f'
(
    game_id String COMMENT 'Home team, date and game number: BOS201804050',
    date Date32,
    game_number UInt8 COMMENT '0 for a single game, 1 and 2 for the halves of a doubleheader',
    day_of_week LowCardinality(String),
    game_type LowCardinality(String) COMMENT 'regular season, world series, league championship, division series, wild card, all-star',

    visitor_team LowCardinality(String),
    visitor_league LowCardinality(String),
    visitor_game_number Int16 COMMENT 'How many games into its season the visiting team was',
    home_team LowCardinality(String),
    home_league LowCardinality(String),
    home_game_number Int16,

    visitor_score Int16,
    home_score Int16,
    outs Int16 COMMENT 'Length of the game in outs; 54 for a nine-inning game both sides completed',
    day_night LowCardinality(String),
    completion_info String COMMENT 'Set when the game was finished on a later date',
    forfeit_info LowCardinality(String),
    protest_info LowCardinality(String),
    park_id LowCardinality(String),
    attendance Int32 COMMENT '-1 where it was not recorded',
    duration_minutes Int32,
    visitor_line_score String COMMENT 'Runs per inning as written on a scoreboard: 000102000. Two digits appear in brackets',
    home_line_score String,

    visitor_ab Int16, visitor_h Int16, visitor_2b Int16, visitor_3b Int16, visitor_hr Int16,
    visitor_rbi Int16, visitor_sh Int16, visitor_sf Int16, visitor_hbp Int16, visitor_bb Int16,
    visitor_ibb Int16, visitor_so Int16, visitor_sb Int16, visitor_cs Int16, visitor_gidp Int16,
    visitor_ci Int16, visitor_lob Int16,
    visitor_pitchers Int16, visitor_er_individual Int16, visitor_er_team Int16,
    visitor_wp Int16, visitor_balks Int16,
    visitor_po Int16, visitor_a Int16, visitor_e Int16, visitor_pb Int16,
    visitor_dp Int16, visitor_tp Int16,

    home_ab Int16, home_h Int16, home_2b Int16, home_3b Int16, home_hr Int16,
    home_rbi Int16, home_sh Int16, home_sf Int16, home_hbp Int16, home_bb Int16,
    home_ibb Int16, home_so Int16, home_sb Int16, home_cs Int16, home_gidp Int16,
    home_ci Int16, home_lob Int16,
    home_pitchers Int16, home_er_individual Int16, home_er_team Int16,
    home_wp Int16, home_balks Int16,
    home_po Int16, home_a Int16, home_e Int16, home_pb Int16,
    home_dp Int16, home_tp Int16,

    ump_home_id LowCardinality(String), ump_home_name String,
    ump_1b_id LowCardinality(String), ump_1b_name String,
    ump_2b_id LowCardinality(String), ump_2b_name String,
    ump_3b_id LowCardinality(String), ump_3b_name String,
    ump_lf_id LowCardinality(String), ump_lf_name String,
    ump_rf_id LowCardinality(String), ump_rf_name String,

    visitor_manager_id LowCardinality(String), visitor_manager_name String,
    home_manager_id LowCardinality(String), home_manager_name String,
    winning_pitcher_id LowCardinality(String), winning_pitcher_name String,
    losing_pitcher_id LowCardinality(String), losing_pitcher_name String,
    saving_pitcher_id LowCardinality(String), saving_pitcher_name String,
    gw_rbi_batter_id LowCardinality(String), gw_rbi_batter_name String COMMENT 'Game winning RBI; recorded 1980 to 1988 only',
    visitor_starting_pitcher_id LowCardinality(String), visitor_starting_pitcher_name String,
    home_starting_pitcher_id LowCardinality(String), home_starting_pitcher_name String,

    visitor_lineup_id Array(String) COMMENT 'The nine starters in batting order',
    visitor_lineup_name Array(String),
    visitor_lineup_position Array(UInt8) COMMENT 'Fielding position, 1 pitcher to 9 right field, 10 designated hitter',
    home_lineup_id Array(String),
    home_lineup_name Array(String),
    home_lineup_position Array(UInt8),

    additional_info String,
    acquisition_info LowCardinality(String) COMMENT 'Y complete, N none, D deduced, P partial',
    source_file LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (date, game_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
