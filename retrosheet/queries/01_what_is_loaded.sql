-- What is here, and how far back each part of it reaches.
--
-- The game logs start with the National Association in 1871. Play-by-play starts later and
-- arrived backwards: Retrosheet's volunteers have been working from the present towards the
-- past since 1989, which is why coverage is total from 1920 and thins out before it.
SELECT * FROM (
SELECT 'games' AS name, count() AS rows, min(date) AS first, max(date) AS last
FROM retrosheet_games
UNION ALL
-- The count is the whole table; the dates come from the games it can be joined to, which is
-- all of them bar the Negro League games the game logs do not cover.
SELECT 'plays', (SELECT count() FROM retrosheet_plays), min(g.date), max(g.date)
FROM retrosheet_plays AS pl INNER JOIN retrosheet_games AS g ON g.game_id = pl.game_id
UNION ALL
SELECT 'people', count(), min(play_debut), max(play_debut) FROM retrosheet_people
UNION ALL
SELECT 'ejections', count(), min(date), max(date) FROM retrosheet_ejections
UNION ALL
SELECT 'parks', count(), min(first_game), max(last_game) FROM retrosheet_parks
)
ORDER BY rows DESC;
