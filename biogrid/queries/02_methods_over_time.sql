-- How interactions have been discovered over the years: reported interactions by experimental system
-- and publication year (from the author field), showing the rise of affinity capture-mass spec.
SELECT
    toUInt16OrZero(extract(author, '\\((\\d{4})\\)')) AS year,
    count() AS interactions,
    round(countIf(experimental_system = 'Two-hybrid') / interactions * 100, 1) AS two_hybrid_pct,
    round(countIf(experimental_system = 'Affinity Capture-MS') / interactions * 100, 1) AS ap_ms_pct,
    round(countIf(experimental_system_type = 'genetic') / interactions * 100, 1) AS genetic_pct,
    round(countIf(experimental_system = 'Proximity Label-MS') / interactions * 100, 1) AS proximity_label_pct
FROM datasets.biogrid_interactions
WHERE year BETWEEN 1990 AND 2026
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'two_hybrid_pct, ap_ms_pct, genetic_pct, proximity_label_pct';
