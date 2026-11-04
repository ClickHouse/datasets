-- Domains that entered the top 10000 this month and were not in the top million a year ago.
SELECT domain, min(rank) AS best_rank_now
FROM tranco WHERE date >= toStartOfMonth(today()) AND rank BETWEEN 1 AND 10000 AND domain NOT IN (SELECT domain FROM tranco WHERE date = toStartOfMonth(today()) - INTERVAL 1 YEAR)
GROUP BY domain ORDER BY best_rank_now LIMIT 1000;
