-- Every plate appearance and baserunning event Retrosheet has transcribed: 18 million rows
-- from 1871 to last season, one for each `play` record in the archive's event files.
--
-- The event string is kept as it was written and is not decoded. `7/F7LD` is a line-drive fly
-- out to left, `64(1)3/GDP` a 6-4-3 double play, `HR/F78XD.1-H` a home run to the gap with the
-- runner on first scoring. It is a real grammar, and the tool that parses all of it is
-- Chadwick's cwevent; `event_type` here classifies only the first token, which answers most
-- questions honestly and leaves the rest visible in `event`.
--
-- The field at https://www.retrosheet.org/eventfile.htm documents the format.
ATTACH TABLE datasets.retrosheet_plays UUID 'be16c694-58c9-5631-8bdf-b6ed2de2cbbd'
(
    game_id String COMMENT 'Joins to retrosheet_games, except for the Negro League games the game logs do not cover',
    seq UInt32 COMMENT 'Position of this play within its game, from 1',
    inning UInt8,
    half UInt8 COMMENT '0 visiting team batting, 1 home team batting',
    batter LowCardinality(String) COMMENT 'Retrosheet person id; joins to retrosheet_people',
    balls_strikes String COMMENT 'Balls and strikes before the pitch, as two digits; ?? where unknown',
    pitches String COMMENT 'One letter a pitch: B ball, C called strike, S swinging strike, F foul, X ball in play. Empty for the many games transcribed without pitch detail',
    event String COMMENT 'The play, in Retrosheet event notation, verbatim',
    event_type LowCardinality(String) COMMENT 'First token of the event classified: single, home run, strikeout, fielded out, stolen base, and so on',
    source_file LowCardinality(String)
)
ENGINE = MergeTree
ORDER BY (game_id, seq)
SETTINGS disk = 'datasets', refresh_parts_interval = 86400;
