-- Every rated game played on lichess.org, with its moves, both players' clocks, and the
-- engine evaluation where somebody asked for one.
--
-- From the monthly PGN exports at https://database.lichess.org/, which is the whole site:
-- lichess has published every rated standard game since January 2013 under CC0.
--
-- The movetext is split up rather than stored as it arrives. `moves` is clean SAN, one token
-- a ply, with the annotation glyphs that lichess adds to analysed games stripped off.
-- `clocks` is the clock reading after each ply, in seconds, and is either empty or exactly
-- as long as `moves`. `evals` is Stockfish's opinion, in centipawns, and is present for
-- about a tenth of games.
--
-- The codecs on those three are measured, not guessed. LZ4 barely touches them - they are 80%
-- of the table - and T64 before ZSTD(9) takes a game from 318 bytes on disk to 203, which over
-- the whole archive is the difference between 2.5 TB and 1.6 TB. ZSTD(12) was tried and bought
-- nothing.
ATTACH TABLE datasets.lichess_games UUID 'f9f7bd79-b097-50fc-b088-991a149dd74b'
(
    game_id String COMMENT 'The eight characters at the end of the lichess URL: https://lichess.org/bcRJNu4b',
    started_at DateTime COMMENT 'UTC',
    speed LowCardinality(String) COMMENT 'UltraBullet, Bullet, Blitz, Rapid, Classical or Correspondence',
    rated Bool,
    tournament_kind LowCardinality(String) COMMENT 'arena or swiss when the game was part of one, empty for an ordinary pairing',
    tournament_id String COMMENT 'The tournament id, when tournament_kind says there was one',
    white String,
    black String,
    result LowCardinality(String) COMMENT '1-0, 0-1, 1/2-1/2, or * for a game with no recorded end',
    white_elo UInt16 COMMENT '0 where the rating was not recorded',
    black_elo UInt16,
    white_rating_diff Int16 COMMENT 'What the game did to the rating',
    black_rating_diff Int16,
    eco LowCardinality(String) COMMENT 'Encyclopaedia of Chess Openings code, A00 to E99',
    opening LowCardinality(String) COMMENT 'The opening name lichess derived from the moves',
    time_control_initial UInt32 COMMENT 'Seconds on the clock at the start; 0 for correspondence',
    time_control_increment UInt16 COMMENT 'Seconds added after each move',
    termination LowCardinality(String) COMMENT 'Normal, Time forfeit, Abandoned, Rules infraction',
    moves Array(LowCardinality(String)) CODEC(ZSTD(9)) COMMENT 'One SAN token a ply, so length(moves) is the game length in plies',
    clocks Array(UInt32) CODEC(T64, ZSTD(9)) COMMENT 'Seconds left after each ply; empty, or the same length as moves',
    evals Array(Int16) CODEC(T64, ZSTD(9)) COMMENT 'Centipawns from white to move, clamped to a hundred pawns. A forced mate in n is 30000 - n, signed for whoever delivers it',

    -- Full-text search over `white` and `black`, case-insensitively. The `preprocessor` folds each
    -- token as it is stored and folds the search term the same way at query time, so the column
    -- itself is untouched and `hasToken(white, 'Word')` matches whatever case the text used.
    --
    -- Only `hasToken`, `hasAllTokens` and `hasAnyTokens` read this index. `LIKE`, `ILIKE`,
    -- `position()`, `match()` and `multiSearchAny()` all scan the column whole - measured, not
    -- assumed. For a phrase, narrow with `hasAllTokens` and recheck adjacency with `position`.
    -- See "Full-text search" in the top-level README.
    INDEX white_text(white) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(white)) GRANULARITY 1,
    INDEX black_text(black) TYPE text(tokenizer = 'splitByNonAlpha', preprocessor = lowerUTF8(black)) GRANULARITY 1
)
ENGINE = MergeTree
ORDER BY (started_at, game_id)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
