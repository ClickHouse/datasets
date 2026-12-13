-- What the symbols say: how much of each commodity's record is withheld (W) or not available (NA).
SELECT commodity,
       count() AS cells,
       countIf(value_text = 'W') AS withheld,
       countIf(value_text = 'NA') AS not_available,
       round(100 * countIf(value IS NULL) / count(), 1) AS pct_missing
FROM usgs_minerals_series
WHERE series = 'ds140'
GROUP BY commodity
ORDER BY withheld DESC
LIMIT 1000;
