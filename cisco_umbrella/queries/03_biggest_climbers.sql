-- Domains that climbed the most in the last 30 days (were in the top million both times).
SELECT domain, argMin(rank, date) AS rank_before, argMax(rank, date) AS rank_now, rank_before - rank_now AS climbed
FROM cisco_umbrella WHERE date IN ((SELECT max(date) FROM cisco_umbrella), (SELECT max(date) - 30 FROM cisco_umbrella))
GROUP BY domain HAVING count() = 2 AND rank_now <= 10000 ORDER BY climbed DESC LIMIT 1000;
