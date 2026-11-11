-- The black lines of 03_annual_increase.sql, as numbers: the average annual increase in global
-- CO2 per decade. The growth itself has tripled since the 1960s.
SELECT
    intDiv(year, 10) * 10 AS decade,
    count() AS years,
    round(avg(growth), 2) AS ppm_per_year,
    argMax(year, growth) AS biggest_year,
    max(growth) AS biggest,
    bar(avg(growth), 0, 3, 30) AS chart
FROM noaa_gml_annual
WHERE gas = 'co2' AND site = 'global' AND growth IS NOT NULL
GROUP BY decade
ORDER BY decade;
