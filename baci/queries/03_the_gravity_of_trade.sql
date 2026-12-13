-- The gravity model's first fact: trade between two countries rises with the size of both.
-- Here just the raw shape of it - the largest bilateral relationships in 2023, which should be
-- the big economies next to each other.
SELECT e.country_name AS exporter, i.country_name AS importer,
       round(sum(b.value) / 1e6, 1) AS billion_usd
FROM baci AS b
INNER JOIN baci_countries AS e ON e.country_code = b.exporter
INNER JOIN baci_countries AS i ON i.country_code = b.importer
WHERE b.year = 2023
GROUP BY exporter, importer
ORDER BY billion_usd DESC
LIMIT 1000;
