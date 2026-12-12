-- Zircon ages and the supercontinent cycle: U-Pb ages of zircons in 100 million year bins.
-- Peaks in zircon crystallisation ages line up with the assembly of supercontinents (Rodinia
-- around 1,000 Ma, Nuna around 1,800, Kenorland around 2,700) because that is when crust was
-- made and preserved. Every analysis counts, not every sample.
SELECT
    floor(v / 100) * 100 AS age_ma,
    count() AS analyses,
    uniqExact(measuremeta_id) AS samples
FROM datasets.macrostrat_measurements
ARRAY JOIN measure_value AS v
WHERE measurement = '238U-206Pb' AND measure_phase = 'zircon' AND v > 0 AND v < 4500
GROUP BY age_ma
ORDER BY age_ma
FORMAT Chart
SETTINGS chart_type = 'bar', chart_y = 'analyses';
