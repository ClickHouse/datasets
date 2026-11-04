-- Cells by mobile country code and network. Which operators the volunteers' phones were attached to,
-- which is a rough proxy for where the contributors were.
SELECT
    mcc,
    mnc,
    count() AS cells,
    uniqExact(lac) AS location_areas,
    round(median(`range`)) AS median_range_m
FROM mylnikov_cells
GROUP BY mcc, mnc
ORDER BY cells DESC
LIMIT 1000;
