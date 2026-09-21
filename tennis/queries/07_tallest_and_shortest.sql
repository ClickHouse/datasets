-- Height against the serve. Every centimetre is an inch of angle over the net, and the aces follow
-- it almost linearly - up to a point, after which moving becomes the problem.
SELECT
    intDiv(winner_ht, 5) * 5 AS height_cm,
    count() AS matches,
    round(avg(w_ace), 2) AS aces_per_match,
    round(100 * sum(w_1stIn) / sum(w_svpt), 1) AS first_serve_in_pct,
    bar(avg(w_ace), 0, 20, 40) AS chart
FROM tennis_matches
WHERE tour = 'atp' AND winner_ht > 150 AND w_svpt > 0
GROUP BY height_cm
HAVING matches > 500
ORDER BY height_cm;
