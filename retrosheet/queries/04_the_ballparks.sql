-- Which parks give up home runs, and which swallow them.
--
-- Denver is a mile above sea level and the ball carries: Coors Field has produced two more
-- runs a game than anywhere else for thirty years, which is why the Rockies keep a humidor.
-- But it is not first for home runs. That is Yankee Stadium, whose right-field fence is 314
-- feet from the plate. Oracle Park in San Francisco is last in the list by a wide margin, and
-- its right field is 309 feet - and then 421 feet to right-centre, into the wind off the bay.
--
-- The effect is the park, not the teams: these are both sides' totals, and visitors change
-- every series.
WITH park_games AS (
    SELECT park_id,
           visitor_hr + home_hr AS home_runs,
           visitor_score + home_score AS runs
    FROM retrosheet_games
    WHERE game_type = 'regular season' AND date >= '1995-01-01'
)
SELECT p.name AS park,
       p.city,
       g.games,
       round(g.home_runs, 2) AS home_runs_per_game,
       round(g.runs, 2) AS runs_per_game
FROM (
    SELECT park_id, count() AS games, avg(home_runs) AS home_runs, avg(runs) AS runs
    FROM park_games GROUP BY park_id HAVING games >= 1000
) AS g
LEFT JOIN retrosheet_parks AS p ON p.park_id = g.park_id
ORDER BY home_runs_per_game DESC;
