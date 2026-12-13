-- The generator against its own definition: each station should hold 1/413 of the rows, centre on
-- its own published mean, and have a standard deviation of 10. The deltas are what a wrong
-- generator would show, and they are the reason the station list is a table rather than a constant.
SELECT d.station,
       count() AS rows,
       round(count() / 1000000000 * 413, 4) AS share_of_expected,
       any(s.mean_temperature) AS published_mean,
       round(avg(d.temperature), 3) AS observed_mean,
       round(avg(d.temperature) - any(s.mean_temperature), 3) AS delta,
       round(stddevPop(d.temperature), 3) AS observed_sigma
FROM one_billion_row_challenge AS d
JOIN one_billion_row_challenge_stations AS s ON s.station = d.station
GROUP BY d.station
ORDER BY abs(delta) DESC
LIMIT 1000;
