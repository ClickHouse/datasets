-- The unemployment rate of every state, now and at the worst of the pandemic.
--
-- Local Area Unemployment Statistics (`la`) is the survey behind every "unemployment in X" story
-- below the national level: about 7,000 areas, from states down to counties and cities. The
-- measure code is the dimension that says what the number is - 03 is the rate, 04 the level, 05
-- the labour force - and `area_type_code` separates the statewide series from the ones inside it.
SELECT
    s.label AS area,
    round(anyIf(o.value, o.date = '2020-04-01'), 1) AS apr_2020,
    round(argMax(o.value, o.date), 1) AS latest,
    max(o.date) AS latest_month
FROM bls_observations AS o
INNER JOIN bls_series AS s ON s.series_id = o.series_id
WHERE o.survey = 'la' AND o.date IS NOT NULL AND o.date >= '2020-01-01'
  AND s.attrs['measure_code'] = '03' AND s.attrs['area_type_code'] = 'A'
  AND s.attrs['seasonal'] = 'S'
GROUP BY area
ORDER BY apr_2020 DESC
LIMIT 1000;
