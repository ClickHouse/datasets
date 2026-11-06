-- Why hitters take a pitch at 3-0 and swing at nothing at 0-2.
--
-- `balls_strikes` is the count the pitch was thrown on, and the whole of a batter's leverage
-- is visible in it. At 2-0 he hits a home run nearly five times as often as at 0-2. At 3-0 he
-- hits almost nothing - because nine times in ten he does not swing, and walks.
--
-- Counts are only recorded for games transcribed pitch by pitch, which is most of them since
-- the 1980s and few before.
SELECT balls_strikes,
       count() AS plate_appearances,
       round(100 * countIf(event_type IN ('single', 'double', 'triple', 'home run')) / count(), 1) AS hit_pct,
       round(100 * countIf(event_type IN ('walk', 'intentional walk')) / count(), 1) AS walk_pct,
       round(100 * countIf(event_type = 'strikeout') / count(), 1) AS strikeout_pct,
       round(100 * countIf(event_type = 'home run') / count(), 2) AS home_run_pct
FROM retrosheet_plays
WHERE match(balls_strikes, '^[0-3][0-2]$') AND event_type != 'no play'
GROUP BY balls_strikes
HAVING plate_appearances > 50000
ORDER BY balls_strikes;
