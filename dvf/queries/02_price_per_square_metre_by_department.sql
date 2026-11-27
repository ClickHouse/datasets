-- The median price of a flat per square metre, by French department, last full year. Only plain sales of exactly one flat count, so the price and the area belong to the same thing.
--
-- A sale with a flat plus a cellar or a parking space still counts: outbuildings (type 3) carry no
-- living area. Sales with no price, or a price under 1,000 euros (transfers that are not market
-- sales), are left out.
WITH sales AS
(
    SELECT
        id_mutation,
        any(code_departement) AS department,
        any(toFloat64(valeur_fonciere)) AS price,
        sumIf(surface_reelle_bati, code_type_local = 2) AS m2
    FROM dvf
    WHERE nature_mutation = 'Vente' AND toYear(date_mutation) = toYear(today()) - 1
    GROUP BY id_mutation
    HAVING countIf(code_type_local = 2) = 1 AND countIf(code_type_local IN (1, 4)) = 0
       AND price >= 1000 AND m2 >= 9
)
SELECT
    department,
    count() AS flats_sold,
    round(median(price / m2)) AS median_eur_per_m2,
    bar(median_eur_per_m2, 0, 12000, 40) AS chart
FROM sales
GROUP BY department
HAVING flats_sold >= 200
ORDER BY median_eur_per_m2 DESC;
