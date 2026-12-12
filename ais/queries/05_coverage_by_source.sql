-- What each feed contributes, month by month. `aishub` is the global terrestrial feed and runs
-- from 2024-03 to now; `marinecadastre` is NOAA's US coastal archive and covers 2024 only, so the
-- overlap year is the one where the same waters are seen twice by different receivers.
SELECT toStartOfMonth(timestamp) AS month,
       data_source,
       count() AS reports,
       uniq(mmsi) AS vessels
FROM ais_positions
GROUP BY month, data_source
ORDER BY month, data_source
FORMAT Chart
SETTINGS chart_series = 'data_source', chart_y = 'reports';
