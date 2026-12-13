-- The most expensive overs ever bowled.
SELECT d.match_id,
       any(m.date) AS date,
       any(m.teams) AS teams,
       d.innings,
       d.over,
       any(d.bowler) AS bowler,
       sum(d.runs_total) AS conceded
FROM cricsheet_deliveries AS d
INNER JOIN cricsheet_matches AS m ON m.match_id = d.match_id
GROUP BY d.match_id, d.innings, d.over
ORDER BY conceded DESC
LIMIT 1000;
