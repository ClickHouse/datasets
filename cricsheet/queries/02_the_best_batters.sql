-- Runs off the bat in T20, for anyone who has faced a thousand legal deliveries. Strike rate is
-- runs per hundred balls, which is the measure that matters in the short format.
SELECT d.batter AS batter,
       count() AS balls_faced,
       sum(d.runs_batter) AS runs,
       round(100 * sum(d.runs_batter) / count(), 1) AS strike_rate,
       countIf(d.runs_batter = 4) AS fours,
       countIf(d.runs_batter = 6) AS sixes
FROM cricsheet_deliveries AS d
INNER JOIN cricsheet_matches AS m ON m.match_id = d.match_id
WHERE m.match_type = 'T20' AND d.extra_wides = 0 AND d.extra_noballs = 0
GROUP BY batter
HAVING balls_faced >= 1000
ORDER BY strike_rate DESC
LIMIT 25;
