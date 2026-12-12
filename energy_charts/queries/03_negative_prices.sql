-- Hours when electricity was worth less than nothing: so much wind and sun on the system that
-- generators paid to keep running rather than shut down and restart.
--
-- Only the bidding zones the source publishes under CC BY are in this table; see
-- energy_charts_price.sql for why the others are not.
SELECT bidding_zone,
       toYear(time) AS year,
       countIf(price < 0) AS negative_intervals,
       round(100 * countIf(price < 0) / count(), 2) AS pct,
       round(min(price)) AS floor_eur_mwh
FROM energy_charts_price
GROUP BY bidding_zone, year
HAVING negative_intervals > 0
ORDER BY negative_intervals DESC
FORMAT Chart
SETTINGS chart_type = 'line', chart_x = 'year', chart_y = 'negative_intervals', chart_series = 'bidding_zone';
