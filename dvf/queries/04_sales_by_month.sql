-- How many homes changed hands in France each month. Counted in sales, not rows, and only sales that include a house or a flat.
--
-- The fall from 2022 into 2023 is the mortgage-rate shock: French mortgage rates went from about 1%
-- to over 4% in eighteen months.
SELECT
    month,
    count() AS home_sales,
    countIf(houses > 0) AS with_a_house,
    countIf(flats > 0) AS with_a_flat,
    bar(home_sales, 0, 100000, 50) AS chart
FROM
(
    SELECT
        toStartOfMonth(any(date_mutation)) AS month,
        countIf(code_type_local = 1) AS houses,
        countIf(code_type_local = 2) AS flats
    FROM dvf
    WHERE nature_mutation IN ('Vente', 'Vente en l''état futur d''achèvement', 'Adjudication')
    GROUP BY id_mutation
    HAVING houses + flats > 0
)
GROUP BY month
ORDER BY month;
