-- The cryo-EM revolution, year by year: structures deposited by method, and the median resolution
-- each method reached. Electron microscopy went from a niche to most new structures in a decade.
SELECT
    toYear(deposited) AS year,
    count() AS entries,
    countIf(method_class = 'diffraction') AS xray,
    countIf(method_class = 'EM') AS cryo_em,
    countIf(method_class = 'NMR') AS nmr,
    round(medianIf(resolution, method_class = 'diffraction'), 2) AS xray_median_resolution,
    round(medianIf(resolution, method_class = 'EM'), 2) AS em_median_resolution
FROM datasets.pdb_entries
WHERE year >= 1990
GROUP BY year
ORDER BY year
FORMAT Chart
SETTINGS chart_y = 'xray, cryo_em, nmr';
