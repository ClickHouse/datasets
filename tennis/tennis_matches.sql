-- Every professional tennis match Tennis My Life has a record of: the ATP tour back to 1967, the
-- WTA back to 1990, the Challenger tour, ATP qualifying draws, and the amateur era before the Open
-- era began. One row is one match, from the winner's point of view - which is the convention the
-- source and the rest of tennis analytics use, so a player's matches are `winner_id = x OR
-- loser_id = x` rather than a home/away pair.
ATTACH TABLE datasets.tennis_matches UUID 'a2a71bc6-7c9b-57fc-99d8-0be1b6fbb0ea'
(
    tour LowCardinality(String),             -- 'atp', 'wta', 'challenger', 'atp_quali', 'amateur'
    live UInt8,                              -- the match came from a tournament still in progress
    tourney_id String,                       -- '2025-9900', unique within a year
    tourney_name LowCardinality(String),
    surface LowCardinality(String),          -- 'Hard', 'Clay', 'Grass', 'Carpet'
    draw_size UInt16,
    tourney_level LowCardinality(String),    -- 'G' slam, 'M' masters, 'A'/'250'/'500' tour, 'D' Davis
                                             -- Cup, 'F' finals, 'C' challenger, 'Q' qualifying
    indoor LowCardinality(String),           -- 'I' or 'O'; empty where the source does not say
    tourney_date Date32,                     -- when the tournament started, not when the match was played.
                                             -- Date32: the amateur records begin at Wimbledon 1877
    match_num UInt32,
    winner_id String,                        -- ATP ids are alphanumeric ('CD85'), WTA ids numeric
    winner_seed UInt16,                      -- 0 for unseeded
    winner_entry LowCardinality(String),     -- 'WC' wildcard, 'Q' qualifier, 'LL' lucky loser, ...
    winner_name String,
    winner_hand LowCardinality(String),      -- 'R', 'L', 'U' unknown
    winner_ht UInt16,                        -- centimetres, 0 where unknown
    winner_ioc LowCardinality(String),       -- country, IOC three-letter code
    winner_age Float32,                      -- in years, at the start of the tournament
    winner_rank UInt32,                      -- 0 where the player was unranked
    winner_rank_points UInt32,
    loser_id String,
    loser_seed UInt16,
    loser_entry LowCardinality(String),
    loser_name String,
    loser_hand LowCardinality(String),
    loser_ht UInt16,
    loser_ioc LowCardinality(String),
    loser_age Float32,
    loser_rank UInt32,
    loser_rank_points UInt32,
    score String,                            -- '6-2 7-6(4)', with 'RET' and 'W/O' where they happened
    best_of UInt8,                           -- 3 or 5
    round LowCardinality(String),            -- 'F', 'SF', 'QF', 'R16', ..., 'RR', 'Q1'
    minutes UInt16,                          -- 0 where not recorded
    -- Serve statistics, winner then loser. Zero throughout the older matches: nobody was counting.
    w_ace UInt16, w_df UInt16, w_svpt UInt16, w_1stIn UInt16, w_1stWon UInt16, w_2ndWon UInt16,
    w_SvGms UInt16, w_bpSaved UInt16, w_bpFaced UInt16,
    l_ace UInt16, l_df UInt16, l_svpt UInt16, l_1stIn UInt16, l_1stWon UInt16, l_2ndWon UInt16,
    l_SvGms UInt16, l_bpSaved UInt16, l_bpFaced UInt16
)
ENGINE = MergeTree
-- By tour only. A partition per tour-year looked tidier, but it is 300 partitions for half a
-- million rows, and on this disk every partition of every rebuild is a separate set of objects to
-- create: the amateur era alone spreads 25,000 matches over 150 of them.
PARTITION BY tour
ORDER BY (tourney_date, tourney_id, match_num)
SETTINGS disk = 'datasets', min_bytes_for_wide_part = '1Gi', refresh_parts_interval = 3600;
