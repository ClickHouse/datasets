-- The price of a Paris flat per square metre, arrondissement by arrondissement and year by year. Paris's twenty arrondissements are communes 75101 to 75120 in DVF.
--
-- Single-flat sales only, as in 02. Read across a row to see whether the post-2022 correction
-- reached every part of the city.
WITH sales AS
(
    SELECT
        any(code_commune) AS commune,
        toYear(any(date_mutation)) AS year,
        any(toFloat64(valeur_fonciere)) AS price,
        sumIf(surface_reelle_bati, code_type_local = 2) AS m2
    FROM dvf
    WHERE code_departement = '75' AND nature_mutation = 'Vente'
    GROUP BY id_mutation
    HAVING countIf(code_type_local = 2) = 1 AND countIf(code_type_local IN (1, 4)) = 0
       AND price >= 10000 AND m2 >= 9
)
SELECT
    toUInt8(toUInt32(commune) - 75100) AS arrondissement,
    round(medianIf(price / m2, year = 2022)) AS y2022,
    round(medianIf(price / m2, year = 2023)) AS y2023,
    round(medianIf(price / m2, year = 2024)) AS y2024,
    round(medianIf(price / m2, year = 2025)) AS y2025,
    round(100 * (y2025 - y2022) / y2022, 1) AS change_pct
FROM sales
GROUP BY arrondissement
ORDER BY arrondissement;
