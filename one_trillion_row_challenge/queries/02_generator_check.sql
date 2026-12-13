-- The generator against its own definition. At a trillion rows each station holds about 2.42
-- billion, so the sample mean lands within a hundredth of the published one — which is what makes
-- a lost per-station offset detectable rather than lost in the noise.
SELECT d.station,
       count() AS rows,
       any(s.mean_temperature) AS published_mean,
       round(avg(d.temperature), 4) AS observed_mean,
       round(avg(d.temperature) - any(s.mean_temperature), 4) AS delta,
       round(stddevPop(d.temperature), 4) AS observed_sigma
FROM one_trillion_row_challenge AS d
JOIN one_trillion_row_challenge_stations AS s ON s.station = d.station
GROUP BY d.station
ORDER BY abs(delta) DESC
LIMIT 1000;
