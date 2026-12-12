-- Crystal structures published per year, and how the measurement changed: colder, sharper, more copper.
-- Median temperature (kelvin), median R1, and the share measured with Cu Kα rather than Mo Kα.
SELECT
    year,
    count() AS structures,
    round(median(temperature)) AS median_temperature_k,
    round(100 * median(r_factor), 2) AS median_r1_pct,
    round(100 * countIf(radiation_type ILIKE 'CuK%') / nullIf(countIf(radiation_type ILIKE 'CuK%' OR radiation_type ILIKE 'MoK%'), 0), 1) AS cu_share_pct,
    round(median(n_atom_sites)) AS median_atom_sites
FROM datasets.cod_structures
WHERE year BETWEEN 1950 AND toYear(today())
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'structures';
