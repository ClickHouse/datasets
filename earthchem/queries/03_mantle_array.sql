-- The mantle array: Sr and Nd isotope ratios by geological setting
-- 87Sr/86Sr and 143Nd/144Nd from the same analysis, summarised per setting. Ridge basalts sit at
-- the depleted end (low Sr ratio, high Nd ratio); ocean islands and arcs spread towards enriched
-- mantle and recycled crust, and cratonic rocks reach furthest. Medians, because a few altered
-- samples skew a mean.
SELECT setting,
       count() AS analyses,
       round(median(sr), 5) AS sr87_sr86,
       round(median(nd), 5) AS nd143_nd144
FROM
(
    SELECT batch_id,
           anyIf(value, variable = 'Sr87_Sr86') AS sr,
           anyIf(value, variable = 'Nd143_Nd144') AS nd
    FROM earthchem_values
    WHERE variable IN ('Sr87_Sr86', 'Nd143_Nd144')
    GROUP BY batch_id
    HAVING countIf(variable = 'Sr87_Sr86') > 0 AND countIf(variable = 'Nd143_Nd144') > 0
) AS r
INNER JOIN
(
    SELECT batch_id, arrayJoin(geologic_settings) AS setting FROM earthchem_analyses
) AS s USING (batch_id)
WHERE sr BETWEEN 0.69 AND 0.8 AND nd BETWEEN 0.511 AND 0.514
GROUP BY setting
ORDER BY sr87_sr86;
