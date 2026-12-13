-- Approximate unique users per region using a 10% sample (SAMPLE BY intHash32(UserID)).
SELECT RegionID, uniq(UserID) * 10 AS approx_users FROM metrica_hits SAMPLE 1/10 GROUP BY RegionID ORDER BY approx_users DESC LIMIT 1000;
